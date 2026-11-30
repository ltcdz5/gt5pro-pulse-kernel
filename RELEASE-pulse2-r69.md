# Pulse2 build #69 · 高压回收优化测试版

适用于真我 GT5 Pro（RMX3888）ColorOS `RMX3888_17.0.0.120(CN01)`。仅用于学习交流和个人测试开发。请保留目标槽 boot 备份，自行承担刷写风险。

## 本版改了什么

#69 以 #68 为基线，只改 `mm/vmscan.c` 的一处回收策略：

- `kswapd` 的 `sc->priority < DEF_PRIORITY - 2` 时，不再把 folio 交给软件异步批次，直接走同步 store。
- 轻压后台仍保留软件异步；direct reclaim / `MADV_PAGEOUT` 原本就是同步，不受影响。
- 压缩算法、批次容量、worker 数量、启动阈值、memcg 记账和回读路径均未改变。

## 高压回读对照

ARM64 QEMU TCG，2 vCPU、1024 MiB、4 KiB 页；同一镜像、同一负载，四对反向顺序冷启动。所有轮次逐页校验通过，无 OOM、panic、`compress_fail` 或 `zs_fail`。

| 压力 | 基线 P99 | #69 P99 | 基线 P99.9 | #69 P99.9 | CPU 变化 |
|---|---:|---:|---:|---:|---:|
| 448 MiB + 64 MiB 文件，第一对 | 517.04 µs | **360.62 µs** | 990.75 µs | **577.04 µs** | +3.9% |
| 448 MiB + 64 MiB 文件，第二对 | 493.52 µs | **360.98 µs** | 902.67 µs | **585.86 µs** | +5.9% |
| 512 MiB 匿名，第一对 | 439.09 µs | **309.10 µs** | 725.86 µs | **475.76 µs** | +0.2% |
| 512 MiB 匿名，第二对 | 364.88 µs | **320.99 µs** | 614.35 µs | **507.73 µs** | +4.6% |

#69 在四轮高压回读中的 `async_batches` 均为 0，基线为 2,015–2,244 批；这是门控生效的直接证据。P99 降低 12–30%，P99.9 降低 17–42%，代价是高压窗口约 4–6% 的 CPU。QEMU 的 CPU 时间不是手机功耗结论。

## 验证

- `vmlinux.symvers` 与 #68 逐字节相同（SHA-256 `d5d991e9922270dc398f0f1486afae5336c553ccda802d7a734689cc52b8f0a6`）。
- `.config` 与 #68 逐字节相同（SHA-256 `6cb65070669e977ebce890be59624aba913c006b17a4932fc55843fa689b4f9c`）。
- 双 OEM 公钥闸门通过；三套原厂模块 CRC mismatch 全 0。
- `mc_accept` 相对原厂基线的 10 个 `zstd_*` CRC 变化来自 #52 的 Zstd 1.6.0 升级，本版没有新增。
- 已 `dd` 写入真机 `_a` 槽并真重启：`boot_completed=1`，`lsmod` 629，`wlan0` / `rmnet_data0` UP，modem `ONLINE`；`compressor=zstd`，`async_enabled=1`。
- 128 MiB 匿名页压出/回读通过：RSS 130,952 → 12 页，`PASS` / `SPARSE-PASS`。
- 应用保活、深睡、功耗、蓝牙配对、独立移动数据流量和长期稳定性未实测。它是日用测试候选，不是稳定版。

## 下载

| 文件 | 用途 |
| --- | --- |
| `Pulse2-AK3-RMX3888-17.0.0.120-69.zip` | AK3 安装包，支持白名单内的历史 Pulse2 版本升级；重复安装 #69 时退出。已离线校验 |
| `boot-pulse2-r69-full.img` | 完整 boot，沿用原厂 AVB 元数据 |
| `boot-pulse2-r69-small.img` | 临时引导镜像 |
| `Pulse-MemGuard-v1.4.2.zip` | KernelSU 厂商内存管理屏蔽模块，配套 WebUI |
| `pulse2-r69-source.tar.gz` | 对应内核与模块源码、配置、构建脚本 |
| `Pulse2-R69-Verification-Report.md` | 完整验证记录 |
| `pulse2-r69-urgent-sync.patch` | #69 相对 #68 的增量补丁 |
| `sha256sums-r69.txt` | 附件 SHA-256 校验清单 |

源码来源及构建步骤见[构建说明](https://github.com/ltcdz5/gt5pro-pulse-kernel/blob/main/source-r69/README.md)。

完整 boot 沿用原厂 AVB 元数据，不代表通过原厂签名验证。本机 bootloader 拒绝 `fastboot flash boot_a/boot_b`，请使用 AK3 或 `dd` 写入。回退使用 #68 完整 boot（SHA-256 `0c246876ff40cf2a3c9f95e0918366c6afe5d24d17cb232c3e211eddb4f2637b`）。

内核基线来自 [OnePlusOSS](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635) 的 `oneplus/sm8635_b_16.0.0_nord_5`，memcomp 原实现来自 [nakixii/memcomp](https://github.com/nakixii/memcomp)。保留原作者署名与 GPL-2.0 许可。
