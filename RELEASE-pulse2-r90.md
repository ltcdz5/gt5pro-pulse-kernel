# Pulse2 #90 · Zstd 混合异步日用候选

以 `#79` 研究线为基线，加一处缺页等待期 folio 引用的最小修复。相对手机此前运行的 `#73`，累计带入持久批次、提交前提前归还、部分收割和紧急 kswapd 异步；生产代码只动 7 个文件，配置与 `vmlinux.symvers` 和 `#73` 逐字节一致，没有新增或删除导出符号。

## 相对 #73 的累计改动

- 持久批次跨 `shrink_folio_list()` 调用保留，减少批次空转。
- 已提交的页在压缩完成后立即归还，不再等整批收尾。
- worker 压完一页就允许回收方取走（部分收割），缩短 folio 持有时间。
- `kswapd` 紧急优先级也允许软件异步（`memcomp.async_urgent=1`）；前台直接回收保持同步。
- 缺页等待不再多持 folio 引用：`mc16_load_resident()` 改用 `folio_put_wait_locked()`，定向 trace 中 `memcomp_release_folio_reclaim()` 由 `refs=2 / ok=0` 变为 `refs=1 / ok=1`。

## 快速性能对照

### 同环境单轮（ARM64 QEMU TCG，4 vCPU，896 MiB 客体，760 MiB 混合负载，回读期 128 MiB `mlock`）

| 指标 | #73 LZ4 同步 | #90 Zstd 混合异步 | 变化 |
|---|---:|---:|---:|
| 填充墙钟 | 6.70 s | 7.64 s | +13.9% |
| 回读墙钟 | 4.93 s | 5.52 s | +11.9% |
| 全周期忙碌 CPU | 20.04 s | 23.07 s | +15.1% |
| 每 MiB 原始量 CPU | 0.106 s | 0.115 s | +8.3% |
| direct 扫描 | 57,664 | 40,576 | −29.6% |
| allocstall | 707 | 634 | −10.3% |
| PSI full | 7.80 s | 5.29 s | −32.2% |
| 压缩池增量 | 90.09 MiB | 95.58 MiB | +6.1% |
| 原始量增量 | 188.58 MiB | 200.38 MiB | +6.3% |
| 有效压缩比（原始/池） | 2.09 : 1 | 2.10 : 1 | +0.3% |
| 探针 P95 | 0.581 ms | 0.732 ms | +25.9% |
| 探针 P99 | 0.769 ms | 1.051 ms | +36.6% |
| 探针 P99.9 | 0.915 ms | 2.862 ms | +212.6% |
| 异步压缩页 | 0 | 36,355 | — |

#90 在这一轮里把直接回收的扫描和阻塞换到了 kswapd 侧：direct 扫描、allocstall、PSI full 都明显下降，压缩比持平。代价是总 CPU 与回读时间上升，调度探针尾部变差。单轮不能区分机制收益与 Zstd 本身的算力成本，也不代表手机功耗或帧时间。

### 原厂 ZRAM 参考（真机 SM8650，512 MiB mixed，2 轮，2026-11-27 基线）

| 指标 | 原厂 ZRAM LZ4 |
|---|---:|
| PAGEOUT | 0.628 / 1.218 s |
| READBACK | 0.669 / 0.776 s |
| 压缩池增量 | 277.6–284.1 MiB |
| 有效压缩比 | 1.84–1.92 : 1 |

ZRAM 会连不可压缩页一起收进去，分母与 memcomp 不同，绝对值也不在同一平台和负载上。可比的是同一 512 MiB 工作量下的池占用与压缩比：memcomp 在 2.09 : 1 附近，高于原厂 LZ4 ZRAM 的 1.84–1.92 : 1。

## 验证

- 真机：`dd` 写入 `boot_a`，回读 `22d25086…` 一致；真重启后 `sys.boot_completed=1`、`uname -v` 为 `#90 SMP PREEMPT Thu Dec 3 00:54:56 CST 2026`。
- 真机状态：`compressor=zstd`、`async_enabled=1`、`boot_compressor=locked`、无 swap；`lsmod` 628，Wi‑Fi、蓝牙、移动数据（NR_SA）正常，`ping` 无丢包。
- 128 MiB 匿名页：`PASS` + `SPARSE-PASS`，回读哈希一致；异步批次 11,123、异步载荷 342,089；`compress_fail`/`async_fail`/`async_queue_fail`/`zs_fail`/`oom_kill` 全 0，`pending_pages=0`。
- 离线：QEMU 数据回读通过；KUnit（KASAN + Lockdep）44 通过、2 跳过、0 失败。
- 构建：`.config`、`vmlinux.symvers` 与 #73 逐字节相同；`.120` 厂商模块 CRC 失配 0（490 / 439 / 60），既有缺失 28 / 28 / 0 无新增；两张 OEM 公钥均在 `Image` 内。
- AK3：离线检查通过，支持从 #73 升级、重复安装提示已安装、未知 boot 拒绝，并只允许当前 `_a` 槽且无 OTA 切槽时写入 `boot_a`。本次真机写入用的是 `dd`，AK3 未在真机执行。

## 下载和回退

- `Pulse2-AK3-RMX3888-17.0.0.120-90.zip`：AK3 安装包，不自动备份。
- `boot-pulse2-r90-full.img`：完整 boot；`boot-pulse2-r90-small.img`：仅用于临时引导。完整 boot 沿用底包 AVB 元数据，不代表通过原厂签名验证。
- `pulse2-r90-source.tar.gz`：对应源码、构建脚本、配置和累计补丁。
- `boot-a-rollback-r73.img`：刷入前 `boot_a` 的逐字节副本（`a0e6304a…`），回退时写回同一分区。
- 校验见 `sha256sums-r90.txt`；完整 boot 的 SHA-256 为 `22d25086efa4c3af838066ae14282092118ffe61ed877c2cf1f434d7e1ee4908`。

尚未进行 60 应用保活、长时稳定性、深睡、功耗和帧时间专项对照。单轮离线数据只作日用选择参考，不是正式性能结论。

仅供学习交流与个人测试开发。真机验证仅覆盖真我 GT5 Pro（RMX3888）ColorOS 17 `RMX3888_17.0.0.120(CN01)`；刷写风险自行承担。
