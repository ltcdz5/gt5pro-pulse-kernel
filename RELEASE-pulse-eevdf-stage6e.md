# Pulse EEVDF Stage 6e · 实验预发布（AutoFDO）

适用于真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17 `RMX3888_17.0.0.120(CN01)`）。

这是一个独立的实验性 Pre-release，供愿意尝鲜、能自行备份和回退的用户试用。它不是稳定版，不替代 [Pulse Stable 1215](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse-stable-1215)，README 的推荐基线仍是 Stable 1215。

本版只有 AutoFDO（ThinLTO + AutoFDO）单构建。

## 本版改动

- 回移植 EEVDF 调度器，支持 CFS 回退（启动参数 `pulse.eevdf=0`）。
- 加入 F2FS 后台 GC nice=19（前台/紧急 GC 临时恢复 nice=0）。
- 加入 zsmalloc 实验 A：空 zspage 释放移出 `pool->lock`。
- 配置调整：关闭 UBSAN；RCU lazy 默认开启；启动 cmdline 追加 `mitigations=off audit=0 arm64.nobti arm64.nomte arm64.nopauth cpuidle.governor=teo` 与 `kasan=off kfence.sample_interval=0`（KASAN/KFENCE 仅运行时关闭）。
- 版本串：`uname -v` 为 `#pulse-eevdf-stage6e SMP PREEMPT Wed Dec 23 01:55:43 CST 2026`，`uname -r` 为 `6.1.157-android14-11-o-gdb34703cc893`。

保留 Memcomp 精简同步执行：默认逐页同步，可在 Addon 中切换 8 页同步批量；软件异步已移除；主动回收控制器默认开启（可运行时 `echo 0 > /sys/kernel/mm/memcomp/proactive_enabled` 关闭）；配套 Addon 1.9.4 继续可用。

## 构建

| 版本 | 编译方式 | 验证范围 |
|---|---|---|
| AutoFDO 版 | ThinLTO + AutoFDO | 构建、symvers、QEMU 调度回归 |

## 验证结果

- Image：38,820,352 字节，SHA-256 `56ad02f46fb672f4e0276bcb661f86959791e171388486b9323904ae976eace1`。
- 完整 boot：201,326,592 字节，SHA-256 `f4ab4965d69b32febed3bc6345b1692c60b9d21e0947a4679b5e40bdb82c7f57`。
- `vmlinux.symvers`：15,639 项，SHA-256 `b4143ec09766b96023dfcf7b47f9fede4bef7bb0b7dd4cd7a39e71f5bf1c6c42`（与 Stable 1215 相同）。
- QEMU（TCG，非真机）：2 vCPU 周期唤醒 p99 773–838 µs、p999 907–1003 µs；8 vCPU 静默环境 p99 1038 / 1051 µs、p999 1861 / 1910 µs；>2 ms 为 0。
- 吞吐：8 vCPU EEVDF 47238 vs CFS 48460（约 -2.5%）；2 vCPU 12 workers 重载 10852.5 vs 12852.5（约 -15.6%）。
- 回退与公平性：`pulse.eevdf=0` 正常（p99 614 µs、p999 1625 µs）；nice 份额与动态 renice 正常。
- 本版尚未刷入真机验证；真机启动、帧时间、游戏、功耗、温升和长期稳定性待验证。

## 已知限制

- 本版是实验预发布，不是全面性能提升：相对 CFS，周期唤醒 p99/p999 仍略逊，2 vCPU 重载吞吐低约 16%。
- 本版尚未刷入真机验证；真机帧时间、游戏、功耗、温升和长期稳定性未做专项 A/B。
- CPU 热插拔等极端场景未做专门压力测试。
- zsmalloc 实验 A 未观察到稳定真机收益；厂商 DLKM 运行时路径本轮未逐项重验。
- 仅面向真我 GT5 Pro / RMX3888 / ColorOS 17 `.120`；其他机型或固件不要刷入。
- boot 仅替换已验证镜像的 kernel payload（复用原 header 与 AVB 元数据，未生成或更换签名密钥）；AVB 元数据继承不代表原厂签名认证。
- 刷写前必须备份当前 `boot`，风险自行承担。

## 文件说明

| 文件 | 用途 |
|---|---|
| `Pulse2-AK3-RMX3888-17.0.0.120-pulse-eevdf-stage6e-afdo.zip` | AutoFDO AK3 刷机包（内嵌完整 boot） |
| `boot-pulse-eevdf-stage6e-full.img` | 完整 boot 镜像，手动 `dd` 使用 |
| `boot-pulse-eevdf-stage6e-small.img` | 精简 boot（完整 boot 前缀裁剪） |
| `Image.pulse-eevdf-stage6e-afdo` | 内核 `Image` |
| `config.pulse-eevdf-stage6e-afdo` | 内核配置 |
| `vmlinux.symvers-pulse-eevdf-stage6e` | 导出符号/CRC 清单 |
| `pulse-eevdf-stage6e.patch` | 本版源码差异（8 个文件） |
| `kernel-93-final.afdo` | AutoFDO profile |
| `QEMU-pulse-eevdf-stage6e.tar.gz` | QEMU 调度回归日志、JSON 与基准源码 |
| `source-pulse-eevdf-stage6e.tar.gz` | 源码、配置、profile、补丁与构建脚本 |
| `Pulse-Kernel-Addon-v1.9.4.zip` | 配套附加模块 |
| `RELEASE-pulse-eevdf-stage6e.md` | 本说明 |
| `VERIFY-pulse-eevdf-stage6e.md` | 验证记录 |
| `SOURCE-pulse-eevdf-stage6e.md` | 源码与构建说明 |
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

- `uname -v` 应包含 `#pulse-eevdf-stage6e`。
- `uname -r` 应为 `6.1.157-android14-11-o-gdb34703cc893`。
- 默认 `exec_mode=page`，在 Addon 中可切换为 `batch`。

## 回退

把刷前备份的 boot 写回当前活动槽；只操作 `boot_a` / `boot_b`。也可回退到 Pulse Stable 1215 的完整 boot。

## 校验值

见 `SHA256SUMS`。关键值：

- Image：`56ad02f46fb672f4e0276bcb661f86959791e171388486b9323904ae976eace1`
- 完整 boot：`f4ab4965d69b32febed3bc6345b1692c60b9d21e0947a4679b5e40bdb82c7f57`
- `vmlinux.symvers`：`b4143ec09766b96023dfcf7b47f9fede4bef7bb0b7dd4cd7a39e71f5bf1c6c42`
