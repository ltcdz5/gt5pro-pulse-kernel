# Pulse2 #69 对应源码

从 [#69 预发布](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse2-r69) 下载 `pulse2-r69-source.tar.gz`，在 Linux 文件系统解包，保留符号链接。

```sh
tar -xzf pulse2-r69-source.tar.gz
cd pulse2-r69
CLANG_BIN=/path/to/clang/bin bash build.sh
bash cert_gate.sh ./out-r69 ./kernel/common
```

使用 Android Clang/LLD 17.0.2、GNU make、GNU binutils、flex、bison、OpenSSL 与 libelf 开发头文件及 pahole。可用 `OUT_DIR` 和 `JOBS` 调整构建。构建工具链或本地模块签名材料不同，二进制哈希会变化。

#69 以 #68 为基线，只改 `mm/vmscan.c` 的一处回收策略：

- `kswapd` 的 `sc->priority < DEF_PRIORITY - 2` 时，不再把 folio 交给软件异步批次，直接走同步 store。
- 轻压后台仍保留软件异步；direct reclaim / `MADV_PAGEOUT` 原本就是同步，不受影响。
- 不改变压缩算法、批次容量、worker 数量、启动阈值、memcg 记账或回读路径。

## 性能证据

ARM64 QEMU TCG，2 vCPU、1024 MiB、4 KiB 页；同一镜像、同一负载，四对反向顺序冷启动。所有轮次逐页校验通过，无 OOM/panic/compress_fail。

| 压力 | 基线 P99 | 候选 P99 | 基线 P99.9 | 候选 P99.9 | CPU 变化 |
|---|---:|---:|---:|---:|---:|
| 448 MiB + 64 MiB 文件，第一对 | 517.04 µs | **360.62 µs** | 990.75 µs | **577.04 µs** | +3.9% |
| 448 MiB + 64 MiB 文件，第二对 | 493.52 µs | **360.98 µs** | 902.67 µs | **585.86 µs** | +5.9% |
| 512 MiB 匿名，第一对 | 439.09 µs | **309.10 µs** | 725.86 µs | **475.76 µs** | +0.2% |
| 512 MiB 匿名，第二对 | 364.88 µs | **320.99 µs** | 614.35 µs | **507.73 µs** | +4.6% |

候选在四轮高压回读中的 `async_batches` 均为 0，基线为 2,015–2,244 批；这是门控生效的直接证据。P99 降低 12–30%，P99.9 降低 17–42%，代价是高压窗口约 4–6% 的 CPU。QEMU 不是手机功耗结论。

## 正确性与构建

- `vmlinux.symvers` 与 #68 逐字节相同（SHA-256 `d5d991e9922270dc398f0f1486afae5336c553ccda802d7a734689cc52b8f0a6`）。
- `.config` 与 #68 逐字节相同（SHA-256 `6cb65070669e977ebce890be59624aba913c006b17a4932fc55843fa689b4f9c`）。
- 双 OEM 公钥闸门通过。
- `mc_accept` 相对原厂基线的 10 个 `zstd_*` CRC 变化来自 #52 的 Zstd 1.6.0 升级，本版没有新增；三套原厂模块 CRC mismatch 全 0。
- #68 的 KUnit 结果为 131 项、126 通过、5 跳过、0 失败；#69 只改 vmscan 的异步门控，新增路径由四对 QEMU 高压回读的逐页校验覆盖。

| 路径 | 内容 |
| --- | --- |
| `kernel/common` | #69 内核树，包含 memcomp 6.1 移植和全部历史修复 |
| `vendor/oplus/kernel` | 构建引用的 OnePlusOSS 厂商源码 |
| `config.pulse2-r69` | 最终构建配置，与 #68 逐字节相同 |
| `patches/pulse2-r68-opt.patch` | #68 相对 #66 的增量补丁 |
| `patches/pulse2-r69-urgent-sync.patch` | #69 相对 #68 的增量补丁 |
| `memguard/` | 配套 MemGuard v1.4.2 模块源码与测试文件 |

本版已 `dd` 写入 RMX3888 `_a` 槽并真重启，`boot_completed=1`；Wi‑Fi、数据网、629 个模块和 128 MiB 压出/回读通过。应用保活、深睡、长期稳定性和功耗仍需自行测试。回退使用 #68 完整 boot（SHA-256 `0c246876ff40cf2a3c9f95e0918366c6afe5d24d17cb232c3e211eddb4f2637b`）。

内核基线来自 [OnePlusOSS](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635) 的 `oneplus/sm8635_b_16.0.0_nord_5`，memcomp 原实现来自 [nakixii/memcomp](https://github.com/nakixii/memcomp)。保留原作者署名与 GPL-2.0 许可；其余来源见仓库 README。
