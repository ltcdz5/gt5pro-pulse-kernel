# Pulse2 #90 验证记录

日期：2026-12-03

## 结论

#90 是 #79 研究线加单点修复后的日用候选。相对手机此前运行的 #73，累计带入
持久批次、提前归还、部分收割、紧急 kswapd 异步，以及缺页等待期多余 folio
引用修复。已在 RMX3888 `_a` 槽写入并真重启，Zstd 混合异步下 128 MiB
压出/回读校验通过。

## 构建

- 源码树：`/home/builder/kwork/r70-arch-research/pulse2-r83-idle/kernel/common`
- 相对 #73 的生产改动：`mm/memcomp/resident.h`、`mm/internal.h`、`mm/filemap.c`
  （`folio_put_wait_locked()` 由 `static` 放开到 mm 内部可见，无新增导出）
- 构建：Android Clang 17.0.2，`KBUILD_BUILD_VERSION=90`
- `uname -v`：`#90 SMP PREEMPT Thu Dec 3 00:54:56 CST 2026`
- `uname -r`：`6.1.157-android14-11-o-gdb34703cc893`（未加后缀）

## 产物

| 文件 | 大小 | SHA-256 |
|---|---:|---|
| `Image.r90` | 37,440,000 | `0d5c367b82a3009116db22492a10b140588eb38fc3d90956fee09dac4b249678` |
| `boot-pulse2-r90-full.img` | 201,326,592 | `22d25086efa4c3af838066ae14282092118ffe61ed877c2cf1f434d7e1ee4908` |
| `boot-pulse2-r90-small.img` | 37,707,776 | `137996f798c9567fac36af6d32682b84f7c4643b4ce94817c1ec2de7c042f0bb` |
| `Pulse2-AK3-RMX3888-17.0.0.120-90.zip` | 15,931,971 | `c3ca36753b083cc716c982533ce37b43f8f8ee669015e70c9aaa207e9c7d6df1` |
| `boot-a-rollback-r73.img` | 201,326,592 | `a0e6304a740c1f5d0d87286464100fe4a7b5961bd5df5d7d36427738e967110a` |

boot 头 cmdline：

```
memcomp.compressor=zstd memcomp.codec_wait=1 memcomp.early_free=1
memcomp.partial_harvest=1 memcomp.async_urgent=1
```

启动兜底算法是 Zstd；MemGuard 保存的选择会覆盖它。AVB 元数据继承自底包，
不代表原厂签名有效。

## 闸门

- `.config` 与 #73 逐字节一致（`6cb65070…`）。
- `vmlinux.symvers` 与 #73 逐字节一致（`d5d991e9…`），无新增或删除导出。
- 厂商模块 CRC 对照：vendor_boot 490 个、vendor_dlkm 439 个、
  system_dlkm 60 个，CRC 失配 0；既有缺失 28 / 28 / 0，无新增。
- `mc_accept.sh` 相对更早的 6.1.157 基线仍报 10 个继承的 `zstd_*` CRC 差异，
  来自 #52 的 Zstd 1.6.0 升级，与 #73 完全相同，不是本版引入。
- 证书列表 2714 字节，两张 1357 字节的 OEM 公钥同时出现在证书列表与
  `Image` 内。

## 离线回归（ARM64 QEMU TCG，760 MiB 混合负载，4 vCPU）

同一轮冷启动交叉四组，逐页回读全部通过：

| 组 | 全周期 CPU | allocstall | PSI full | 探针 P99 | 异步页 | 净释放 |
|---|---:|---:|---:|---:|---:|---:|
| #73 LZ4 同步 | 21.28 s | 744 | 8.26 s | 0.797 ms | 0 | 102.48 MiB |
| #90 LZ4 同步 | 21.68 s | 715 | 8.36 s | 0.694 ms | 0 | 101.02 MiB |
| #73 Zstd 混合 | 19.19 s | 767 | 7.97 s | 0.570 ms | 0 | 104.41 MiB |
| #90 Zstd 混合 | 21.81 s | 624 | 5.04 s | 1.098 ms | 36,708 | 105.45 MiB |

#90 把 direct reclaim 的扫描从 69k/62k 降到 40k，allocstall 与 PSI full
明显低于 #73；代价是探针 P99/P99.9 上升（单轮，尾部仍有波动）。
Zstd 同步路径本版没有启用异步池，#73 那一行的异步页为 0 是同一原因。

KUnit（x86_64 KASAN + Lockdep + DEBUG_LIST + DEBUG_ATOMIC_SLEEP）：
`memcomp-lifecycle` 44 通过、2 跳过、0 失败；resident 专项红绿对照覆盖
`waiting_refs` 从 3 降到 2。

## 真机

- 写入 `boot_a` 后回读 `22d25086…`，与完整镜像一致。
- 重启后 `sys.boot_completed=1`、槽位 `_a`、`uname -v` 为 `#90`。
- `lsmod` 628；`qca_cld3_kiwi_v2`、`btpower`、`bt_fm_slim`、`cfg80211`、
  `mac80211`、`rfkill` 全部加载；`wlan0` 存在，移动数据 `NR_SA`，
  `ping 223.5.5.5` 2/2 无丢包。
- 首次开机被 MemGuard 的旧配置覆盖成 LZ4 同步；改
  `/data/adb/pulse-memguard/{codec,async}` 为 `zstd` / `1` 后重启，
  `compressor=zstd`、`async_enabled=1`、`boot_compressor=locked`。
- 该配置下 `memtest_a64 128`：`PASS`、`SPARSE-PASS`，回读哈希一致；
  `stat` 原始量 34.8→81.0 MB，压缩量 7.27→17.2 MB，池 8.0→18.5 MB；
  异步批次 698、异步载荷 21,863；`compress_fail`、`async_fail`、
  `async_queue_fail`、`zs_fail`、`oom_kill` 均为 0。
- `dmesg` 无 memcomp 相关 BUG/Oops/panic/WARN。模块加载期存在厂商模块的
  `proc_register` / `internal_create_group` 重复注册告警，来自
  `init`/`modprobe` 加载 oplus 系列模块，与本版改动无关。

## AK3

`check_r90_ak3.py` 离线通过：ZIP 内 boot 哈希与 `expected` 一致、
`sh -n` 通过、从 #73 升级允许、重复安装 #90 提示已安装、未知 boot 拒绝。
额外加了槽位保护：只允许当前槽为 `_a` 且无 OTA 切槽时写入 `boot_a`，
`running_b` 与「OTA 已安排切到 b」均被拒绝。

本次真机安装用的是 `dd`，AK3 只做了离线校验，未在真机执行。

## 回退

- `boot-a-rollback-r73.img` 是刷入前 `boot_a` 的逐字节副本，已放在
  `/data/local/tmp/boot-a-rollback-r73.img`。
- 回退命令（只写 `boot_a`）：

```
su -c 'dd if=/data/local/tmp/boot-a-rollback-r73.img of=/dev/block/by-name/boot_a bs=4M conv=fsync'
```

写后回读应为 `a0e6304a740c1f5d0d87286464100fe4a7b5961bd5df5d7d36427738e967110a`。

## 未覆盖

- 60 应用保活、长时间高压、深睡唤醒、功耗与帧时间未做。
- 探针 P99/P99.9 在单轮中高于 #73，尾部改善仍受噪声限制。
- LZ4 不提供异步；Zstd 异步只作用于 kswapd，前台直接回收保持同步。
