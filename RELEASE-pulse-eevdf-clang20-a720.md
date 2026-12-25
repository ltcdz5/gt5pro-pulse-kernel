# Pulse EEVDF · 实验预发布（Clang 20 + A720）

适用于真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17 `RMX3888_17.0.0.120(CN01)`）。

这是一个独立的实验性 Pre-release，供愿意尝鲜、能自行备份和回退的用户试用。它不是稳定版，不替代 [Pulse Stable 1215](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse-stable-1215)，README 的推荐基线仍是 Stable 1215。

本版为单一构建：Android Clang 20.0.0（r547379）+ `-mtune=cortex-a720` + ThinLTO，无 AutoFDO。

## 本版改动

- 回移植 EEVDF 调度器，支持启动参数 `pulse.eevdf=0` 回退原生 CFS。
- 调度器改为默认 tick 模式，`pulse.hrtick=1` 可启用 hrtick；保留 eligibility、deadline、公平性和唤醒抢占语义。
- 优化 EEVDF 调度热路径：运行中的任务保持在 deadline 树内维护，减少切换时的队列操作。
- 升级编译工具链到 Android Clang 20.0.0（r547379）；使用 `-mtune=cortex-a720` 做保守核心调优，不改变指令集；保留 ThinLTO、CFI、KASAN/KFENCE 等配置，关闭 AutoFDO。
- 保留 Memcomp 精简同步执行（默认逐页，可切 8 页同步批量；软件异步已移除；主动回收控制器默认开启）、F2FS 后台 GC nice=19、zsmalloc 实验 A，以及 Stable 1215 的存储、网络和兼容修复。
- 版本串：`uname -v` 为 `#1 SMP PREEMPT Fri Dec 25 14:02:47 CST 2026`，`uname -r` 为 `6.1.157-android14-11-o-gdb34703cc893`。

## 构建

| 版本 | 编译方式 | 验证范围 |
|---|---|---|
| Clang 20 + A720 版 | ThinLTO（无 AutoFDO） | 构建、symvers、QEMU 调度回归、真机亮屏初测 |

## 验证结果

- Image：38,554,112 字节，SHA-256 `ae61a13754c2f0229fe2600b2671ff549a7f84cf0e8a935b22f2af8013c85aeb`。
- 完整 boot：201,326,592 字节，SHA-256 `b31fd3d8496c3e5d0e4342f2b366b64ffaf3ce7e2bd96e7dceb5923fba642a75`。
- `vmlinux.symvers`：15,645 项，与本轮构建基线对比 `lost=0 / added=0 / changed=0`。
- QEMU（TCG，非真机）8 vCPU：`tput_stat` 54,873 iters、4,326 context switches、9,794 arch_timer interrupts / 5s；`schedcheck` 通过；无 panic/Oops/BUG/WARNING。
- 真机亮屏初测：已刷入 `boot_a` 启动，完成两轮串行微基准与延迟测试；CPU7 唤醒 p99 89–97 µs，吞吐/公平性与前序 EEVDF 构建同水平；完整游戏、功耗、温升和长期稳定性矩阵尚未完成。

## 已知限制

- 本版是实验预发布，不是相对 CFS 的全面性能提升。
- 真机完整游戏、功耗、温升和长期稳定性矩阵尚未完成；启动日志中观察到厂商 `oplus_bsp_schedinfo` 路径的 `new_slab` 告警，已记录待继续观察。
- 仅面向真我 GT5 Pro / RMX3888 / ColorOS 17 `.120`；其他机型或固件不要刷入。
- boot 仅替换已验证镜像的 kernel payload（复用原 header 与 AVB 元数据，未生成或更换签名密钥）；AVB 元数据继承不代表原厂签名认证。
- 刷写前必须备份当前 `boot`，风险自行承担。

## 文件说明

| 文件 | 用途 |
|---|---|
| `Pulse2-AK3-RMX3888-17.0.0.120-pulse-eevdf-clang20-a720.zip` | AK3 刷机包（内嵌完整 boot） |
| `boot-pulse-eevdf-clang20-a720-full.img` | 完整 boot 镜像，手动 `dd` 使用 |
| `boot-pulse-eevdf-clang20-a720-small.img` | 精简 boot（完整 boot 前缀裁剪） |
| `Image.pulse-eevdf-clang20-a720` | 内核 `Image` |
| `config.pulse-eevdf-clang20-a720` | 内核配置 |
| `vmlinux.symvers-pulse-eevdf-clang20-a720` | 导出符号/CRC 清单 |
| `QEMU-pulse-eevdf-clang20-a720.tar.gz` | QEMU 调度回归日志与基准源码 |
| `Pulse-Kernel-Addon-v1.9.4.zip` | 配套附加模块 |
| `RELEASE-pulse-eevdf-clang20-a720.md` | 本说明 |
| `VERIFY-pulse-eevdf-clang20-a720.md` | 验证记录 |
| `SHA256SUMS` | 全部附件 SHA-256 |

## 安装

1. 备份当前活动槽 `boot`，确认设备已解锁并具备 KernelSU / APatch root。
2. 用 Kernel Flasher / Recovery 安装 AK3 zip（安装器会校验 RMX3888、Android 17、目标 boot 内核版本与镜像哈希，写入后回读校验）；或手动 `dd` 完整 boot 到当前活动槽 `boot_a` / `boot_b`。
3. 不要刷写 `init_boot`、`vendor_boot`、`super` 或其他分区。
4. 需要切换逐页/8 页批量或管理主动回收时，安装 `Pulse-Kernel-Addon-v1.9.4.zip`，并确保有支持 `my_stock` 的元模块。

## 刷入后确认

```sh
adb shell getprop sys.boot_completed
adb shell getprop ro.boot.slot_suffix
adb shell uname -v
adb shell uname -r
adb shell su -c 'cat /sys/kernel/mm/memcomp/exec_mode'
```

- `uname -v` 应包含 `#1 SMP PREEMPT Fri Dec 25 14:02:47 CST 2026`。
- `uname -r` 应为 `6.1.157-android14-11-o-gdb34703cc893`。
- 默认 `exec_mode=page`，在 Addon 中可切换为 `batch`。

## 回退

把刷前备份的 boot 写回当前活动槽；只操作 `boot_a` / `boot_b`。也可回退到 Pulse Stable 1215 的完整 boot。

## 校验值

见 `SHA256SUMS`。关键值：

- Image：`ae61a13754c2f0229fe2600b2671ff549a7f84cf0e8a935b22f2af8013c85aeb`
- 完整 boot：`b31fd3d8496c3e5d0e4342f2b366b64ffaf3ce7e2bd96e7dceb5923fba642a75`
- `vmlinux.symvers`：`a669902edb6fd930d778240a2c0269f3832717f193a3084f7972a58e74427ab0`
