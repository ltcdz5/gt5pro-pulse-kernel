# Pulse EEVDF Stage 6e 验证记录

日期：2026-12-23

## 构建身份

| 项目 | 值 |
|---|---|
| 版本串 | `#pulse-eevdf-stage6e SMP PREEMPT Wed Dec 23 01:55:43 CST 2026` |
| kernel release | `6.1.157-android14-11-o-gdb34703cc893` |
| Image | 38,820,352 字节，SHA-256 `56ad02f46fb672f4e0276bcb661f86959791e171388486b9323904ae976eace1` |
| 完整 boot | 201,326,592 字节，SHA-256 `f4ab4965d69b32febed3bc6345b1692c60b9d21e0947a4679b5e40bdb82c7f57` |
| small boot | 39,088,128 字节，SHA-256 `4aa7a8035a28a0f9a46b7d6a632f0a7972c7f878dd9ac8671de799409197fcef` |
| 配置 | 208,087 字节，SHA-256 `8fa8f07ef1a99d9205641905ed0ea18a45670ecd7027a15176da9c8c1a80ca4c` |
| `vmlinux.symvers` | 940,502 字节，15,639 项，SHA-256 `b4143ec09766b96023dfcf7b47f9fede4bef7bb0b7dd4cd7a39e71f5bf1c6c42` |
| AutoFDO profile | `kernel-93-final.afdo`，969,523 字节，SHA-256 `c87462e1e288434996ae31db84f4eabaa36ea561cfecc0be085e11db9759ea31` |
| 源码 patch | `pulse-eevdf-stage6e.patch`，SHA-256 `04f708018b8c20d3afb7f4197ef3718adc8f91613410ab823219fad9630fc64a` |

## 源码与构建

- 基线提交：`7f91bfe76aa7ffb27e09f353d238a6cbb9ab5f95`（`fix: close post-audit cleanup gaps`）。
- 本版叠加 8 个文件改动，`git diff` 与 `pulse-eevdf-stage6e.patch` 逐字节一致；`git diff --check` 无输出；改动统计 8 files changed, 666 insertions(+), 66 deletions(-)。
- 改动文件：`fs/f2fs/gc.c`、`include/linux/sched.h`、`kernel/sched/{core.c,debug.c,fair.c,features.h,sched.h}`、`mm/zsmalloc.c`。
- 构建：Android Clang 17.0.2，ThinLTO + AutoFDO；AutoFDO 生效（`fair.o.cmd` 含 `fprofile-sample-use`，`.vmlinux.cmd` 含 `lto-sample-profile`）；构建日志无 warning/error。
- 关键配置：`CONFIG_LOCALVERSION="-android14-11-o-gdb34703cc893"`、`CONFIG_LTO_CLANG_THIN=y`、`CONFIG_AUTOFDO_CLANG=y`、`CONFIG_HZ=250`、`CONFIG_SCHED_CLASS_EXT=y`、`CONFIG_SCHED_DEBUG=y`、`CONFIG_DEBUG_LIST=y`、`CONFIG_KASAN=y`、`CONFIG_KFENCE=y`、`CONFIG_UBSAN` 未设置、`CONFIG_MEMCOMP=y`、`CONFIG_MEMCOMP_DEBUG_STATS=y`、`CONFIG_MEMCOMP_PROACTIVE_CONTROLLER=y`；`.scmversion` 为空文件。
- KMI：`vmlinux.symvers` 15,639 项，与 Stable 1215 完全一致（SHA-256 `b4143ec0...`）；`scan_control` 128 B 的编译期 static_assert 通过（`android_vendor_data1` 偏移 120）；`memcomp_deferred` 为 208 B。

## QEMU 调度回归（TCG，非真机）

| 场景 | 结果 | 证据 |
|---|---|---|
| 2 vCPU 周期唤醒（2 轮） | p99 773–838 µs，p999 907–1003 µs，>2 ms 0 次 | `pub-s6e-2v.json` |
| 8 vCPU 周期唤醒（静默 2 轮） | p99 1038 / 1051 µs，p999 1861 / 1910 µs，>2 ms 0 次 | `pub-s6e-8v-b.json` |
| 2 vCPU CFS 回退 | p99 614 µs，p999 1625 µs，>2 ms 0 次 | `pub-s6e-cfs.json` |
| 8 vCPU 吞吐（12 workers，5 s） | EEVDF 47238 vs CFS 48460（约 -2.5%） | `tput-results/pub-s6e-tput8*.json` |
| 2 vCPU 重载吞吐（12 workers，5 s） | EEVDF 中位 10852.5 vs CFS 12852.5（约 -15.6%） | `tput-results/pub-s6e-tput2*.json` |
| `share_bench` | nice=-10：2,638,391 / 2,638,856 µs；nice=10：30,288 / 30,538 / 30,788 µs | `pub-s6e-share.log` |
| `renice` | worker0 4,041,098 µs；worker1 1,414,251 µs | `pub-s6e-renice.log` |

- 所有回归日志未见 `Kernel panic`、`Oops:`、`BUG:`、`EEVDF scheduling fail`。
- `pub-s6e-8v` 第一轮记录中第 2 个 run 出现环境抖动导致的 62 ms 长尾；静默复测采用 `pub-s6e-8v-b`。
- 原始结果与基准源码打包在 `QEMU-pulse-eevdf-stage6e.tar.gz`（SHA-256 `b855f18a1fe229c3e9e67a47422bc5a18917cb36a66441beadbde2680e6cba10`）。

## 真机状态

- 本版尚未刷入真机验证。真机启动、帧时间、游戏、功耗、温升与长期稳定性待验证。

## Boot 与 AVB

- 完整 boot：201,326,592 字节；magic `ANDROID!`，header_version 4；`kernel_size=38820352`，payload 位于偏移 4096，SHA-256 与 `Image.pulse-eevdf-stage6e-afdo` 一致。
- 复用已验证模板的 header 与 AVB 元数据，仅更新 kernel payload 与 kernel_size；header 除 kernel_size 的 1 个字节外逐字节一致。
- AVB footer：`AVBf`，`original_image_size=38825984`，`vbmeta_offset=38825984`，`vbmeta_size=2496`，vbmeta 内容与模板逐字节一致（`AVB0`）。
- boot cmdline：`memcomp.compressor=zstd memcomp.codec_wait=1 memcomp.early_free=1 memcomp.partial_harvest=1 memcomp.async_urgent=1 memcomp.sync_batch_pages=8 kasan=off kfence.sample_interval=0`。
- small boot 为完整 boot 前 39,088,128 字节；header、kernel payload 与 vbmeta 区域与完整 boot 一致。

## AK3 安装包

- 由 Stable 1215 AK3 模板生成；`META-INF/com/google/android/update-binary`、`updater-script`、`tools/ak3-core.sh`、`tools/busybox`、`LICENSE` 与模板逐字节一致。
- `anykernel.sh` 更新：`kernel.string`、显示文案、`expected=f4ab4965...`；新增 `is_rmx3888()` 设备型号检查，保留 Android 17、Oplus 平台、目标 boot 内核版本 ≥ 6.1.157、槽位/OTA 检查与写入回读校验。
- `pulse2-boot.img` 的 SHA-256 为 `f4ab4965...`，与完整 boot 一致；zip 完整性校验通过，`sh -n anykernel.sh` 通过。
- `Pulse2-AK3-RMX3888-17.0.0.120-pulse-eevdf-stage6e-afdo.zip`：16,558,667 字节，SHA-256 `b14aa9f749671c4e2418caf61ae9cc68d6668d95d1eaa87220f5c8e65e2107a6`。

## 源码包

- `source-pulse-eevdf-stage6e.tar.gz`：包含 8 文件改动后的 `kernel/common`（含空 `.scmversion`）、`vendor/oplus`、配置、AutoFDO profile、`pulse-eevdf-stage6e.patch`、构建脚本、RELEASE/VERIFY/SOURCE 文档与 `vmlinux.symvers`。
- 已排除构建输出与备份文件（`out-*`、`*.orig`、`.checkpatch*`、`__pycache__`）。
- 归档内文件清单与 SHA-256 生成后校验；哈希见 `SHA256SUMS`。

## 未验证项

- 本版尚未刷入真机：启动、帧时间、游戏、功耗、温升、长期保活均未验证。
- CPU 热插拔等极端场景未做专门压力测试。
- 厂商 DLKM 运行时路径本轮未逐项重测；静态证据为 `vmlinux.symvers` 与 Stable 1215 完全一致。
- 本版调度回归未重复执行完整 Memcomp KUnit / page-batch QEMU 套件。
