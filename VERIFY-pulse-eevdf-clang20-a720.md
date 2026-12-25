# Pulse EEVDF · Clang 20 + A720 验证记录

日期：2026-12-25

## 构建身份

| 项目 | 值 |
|---|---|
| 版本串 | `#1 SMP PREEMPT Fri Dec 25 14:02:47 CST 2026` |
| kernel release | `6.1.157-android14-11-o-gdb34703cc893` |
| 编译器 | Android Clang 20.0.0（r547379），LLD 20.0.0 |
| 编译选项 | ThinLTO；`KCFLAGS="-mtune=cortex-a720"`；无 `-mcpu`；无 AutoFDO |
| Image | 38,554,112 字节，SHA-256 `ae61a13754c2f0229fe2600b2671ff549a7f84cf0e8a935b22f2af8013c85aeb` |
| 完整 boot | 201,326,592 字节，SHA-256 `b31fd3d8496c3e5d0e4342f2b366b64ffaf3ce7e2bd96e7dceb5923fba642a75` |
| small boot | 39,022,592 字节，SHA-256 `0ddfaa61023f82bf7b044ccf6351db09661f9de186436d972ddf535d7cc09a34` |
| 配置 | 208,097 字节，SHA-256 `9dd03fb79d9e8c85c6a1fb16f829c98896498fdc5bc57dd5c3bbd26b2cbf68c9` |
| `vmlinux.symvers` | 940,793 字节，15,645 项，SHA-256 `a669902edb6fd930d778240a2c0269f3832717f193a3084f7972a58e74427ab0` |
| AK3 安装包 | 16,106,498 字节，SHA-256 `ff55fae654fb2a466b071bed7bc74f2370eadcd28b45fc93a63a12cd0fa252c0` |
| QEMU 证据包 | 11,911 字节，SHA-256 `58450d0b6e5eb8a54a443283fd4d83ec1d96d2acb0ee40c87590afa6d17af742` |

## 源码与构建

- 构建成功，无编译 error；`vmlinux.symvers` 15,645 项，与本轮构建基线对比 `lost=0 / added=0 / changed=0`。
- 关键配置：`CONFIG_LOCALVERSION="-android14-11-o-gdb34703cc893"`、`CONFIG_LTO_CLANG_THIN=y`、`# CONFIG_AUTOFDO_CLANG is not set`、`CONFIG_HZ=250`、`CONFIG_SCHED_DEBUG=y`、`CONFIG_DEBUG_LIST=y`、`CONFIG_KASAN=y`、`CONFIG_KFENCE=y`、`# CONFIG_UBSAN is not set`、`CONFIG_MEMCOMP=y`、`CONFIG_MEMCOMP_DEBUG_STATS=y`、`CONFIG_MEMCOMP_PROACTIVE_CONTROLLER=y`。
- `CONFIG_CMDLINE` 包含 `mitigations=off audit=0 arm64.nobti arm64.nomte arm64.nopauth cpuidle.governor=teo`；boot cmdline 追加 `kasan=off kfence.sample_interval=0`（KASAN/KFENCE 仍编译在内，仅运行时关闭）。

## QEMU 调度回归（TCG，非真机）

| 场景 | 结果 | 证据 |
|---|---|---|
| 8 vCPU 吞吐/调度计数（Clang 20 构建） | `iters=54873`，`ctxt=4326`，`arch_timer=9794`，`ipi=86` / 5s | `QEMU-pulse-eevdf-clang20-a720.tar.gz` |
| `schedcheck`（Clang 20 构建） | 全部通过；cgroup 权重 ratio 3.06、三组 50.1/24.9/25.0、迁移、睡眠唤醒 p99 436 µs、burst max/min 1.11、RT/fair 正常 | 同上 |
| all-runnable 优化前后对照 | 8 vCPU `tput12` ctxt 4399/4101→3218/3843、timer 9750/9881→7669/9899；2 vCPU 无系统性退化；延迟/公平性/正确性无系统性退化 | `results/v59-ab-summary.jsonl` |

- 所有日志未见 `Kernel panic`、`Oops:`、`BUG:`、`WARNING:`。
- QEMU TCG 绝对值不代表真机性能；结果仅用于调度正确性、计数与相对对照。

## 真机亮屏初测

- 设备：RMX3888 / SM8650 / Android 17，活动槽 `_a`；`boot_a` SHA-256 与发布完整 boot 一致（`b31fd3d8…`），`boot_b` 未动。
- 启动后 `sys.boot_completed=1`；`uname -v` 为 `#1 SMP PREEMPT Fri Dec 25 14:02:47 CST 2026`，`uname -r` 为 `6.1.157-android14-11-o-gdb34703cc893`。
- 亮屏串行两轮微基准：吞吐 40,344–45,686 iters；`arch_timer` 7,473–8,102 / 3 s；CPU7 唤醒 p99 89–97 µs；CPU0 第一轮 p99 304 µs、无 over1ms，第二轮 p99 611 µs、出现 1 次 over1ms/over2ms。
- `devlat`：CPU0 idle mean 14.3/13.9 µs，contended_2 27.0/25.6 µs，contended_6 52.9/51.9 µs；CPU7 idle 7.2/6.9 µs，contended 9.3/9.2 µs。
- `sleepfair`：equal duty 约 48.8%，weighted/light 方向正常。
- 启动日志观察到 `WARNING: CPU:5 PID:8756 at mm/slub.c:2018 new_slab+0x31c/0x3c0`，调用路径来自 `oplus_bsp_schedinfo`；尚未与上一构建逐项对照，记录为待观察项。

## Boot 与 AVB

- 完整 boot：201,326,592 字节；magic `ANDROID!`，header_version 4；kernel payload 位于偏移 4096，与 `Image.pulse-eevdf-clang20-a720` 逐字节一致。
- 复用已验证模板的 header 与 AVB 尾部，仅替换 kernel payload；未生成或更换签名密钥。AVB 元数据继承不代表原厂签名认证。
- small boot 为完整 boot 前 39,022,592 字节；header、kernel payload 与 vbmeta 区域与完整 boot 一致。

## AK3 安装包

- 由 Stable 1215 AK3 模板生成；`META-INF/com/google/android/update-binary`、`updater-script`、`tools/ak3-core.sh`、`tools/busybox`、`LICENSE` 与模板逐字节一致。
- `anykernel.sh` 更新 `kernel.string`、显示文案与 `expected=b31fd3d8…`；保留 RMX3888 设备检查、Android 17、Oplus 平台、目标 boot 内核版本 ≥ 6.1.157、槽位/OTA 检查与写入回读校验。
- `pulse2-boot.img` 的 SHA-256 为 `b31fd3d8…`，与完整 boot 一致；zip 完整性校验通过，`sh -n anykernel.sh` 通过。

## 未验证项

- 真机完整游戏、帧时间、功耗、温升和长期稳定性矩阵尚未完成。
- CPU 热插拔等极端场景未做专门压力测试。
- 厂商 DLKM 运行时路径本轮未逐项重测；静态证据为 `vmlinux.symvers` 门禁通过。
- 本版调度回归未重复执行完整 Memcomp KUnit / page-batch QEMU 套件。
