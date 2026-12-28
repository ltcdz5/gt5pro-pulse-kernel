<div align="center">

<img src="assets/pulse-kernel-banner.svg" alt="Pulse Kernel for Realme GT5 Pro" width="100%">

### 面向真我 GT5 Pro 的 Android 内核与配套控制模块

[![Latest release](https://img.shields.io/github/v/release/ltcdz5/gt5pro-pulse-kernel?style=flat-square&label=release&color=2f81f7)](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/latest)
[![Stars](https://img.shields.io/github/stars/ltcdz5/gt5pro-pulse-kernel?style=flat-square&color=2f81f7)](https://github.com/ltcdz5/gt5pro-pulse-kernel/stargazers)
![Linux 6.1.157](https://img.shields.io/badge/Linux-6.1.157-111827?style=flat-square&logo=linux&logoColor=white)
![Android 17](https://img.shields.io/badge/Android-17-3ddc84?style=flat-square&logo=android&logoColor=white)
![License](https://img.shields.io/badge/license-GPL--2.0--only-22c55e?style=flat-square)

[下载](#下载) · [安装](#三步安装) · [架构](#架构) · [验证](#验收基线) · [源码](#源码与构建) · [Releases](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases)

</div>

---

## 项目简介

Pulse Kernel 是一套面向 **真我 GT5 Pro** 的内核和配套模块。

它主要解决三件事：

- **内存压缩更直接**：回移植memcomp，不使用zram。减少后台压缩链路，把需要的工作放回回收请求本身完成。
- **日常切换更简单**：默认逐页同步，也可以手动切到 8 页批量；不需要额外守护进程。
- **安装和观察更方便**：配套 Addon 可以切换模式、控制主动回收、查看效果，并处理 ColorOS 内存策略干扰。

当前版本：**Pulse Stable 1215**。

> [!NOTE]
> 最新实验预发布：[Pulse EEVDF · Alioth #59](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse-eevdf-alioth-59)（供尝鲜与验证，不替代 Stable 1215）。

> [!IMPORTANT]
> 仅面向 `RMX3888 / SM8650 / ColorOS 17 RMX3888_17.0.0.120(CN01)`。
> 刷写前备份当前 `boot`，不要在未知固件或其他机型上直接使用。复用源码请正确标注署名和许可！！！

### 最新预发布变更

- 特别感谢 [shore0227/Alioth_Kernel](https://github.com/shore0227/Alioth_Kernel)。从 W2 #49 起收窄普通唤醒补偿，修正迁移、改权重、时间片与空闲均衡，补齐厂商调度钩子。
- 引入 Alioth 的 sched_ext、BPF 和 game_opt 实现。进入游戏并保留厂商用户态控制才具备激活条件。未验证实际接管或帧率提升。
- 调整 Memcomp 批处理、缺页、写回、主动回收与碎片整理。Addon 1.9.9 改进控制器和 WebUI，在匹配的 16 GB .120 固件上调整部分后台清理规则。保留手动清理和系统兜底。
- 亮度同值去重窗口可调。使用 Android Clang 17.0.2、ThinLTO，无 AutoFDO。公开重编版已做 QEMU 验证，尚未刷机验证。
- [实验版安装、下载清单与校验值](RELEASE-pulse-eevdf-alioth-59.md) · [源码与许可](SOURCE-pulse-eevdf-alioth-59.md) · [验证范围](VERIFY-pulse-eevdf-alioth-59.md)。下文安装与验收基线仍为 Stable 1215。

## 特性与补丁

- [x] **精简 Memcomp 执行架构**：默认逐页同步，可选 8 页同步批量；软件异步路径已删除。
- [x] **对齐原厂回收接口**：恢复 `scan_control` 原厂布局，补齐 MGLRU/回收 hook、`isolate_folio` 和 UFS 兼容导出。
- [x] **ThinLTO / AutoFDO 双构建**：两版使用同一源码和功能配置，只差 `CONFIG_AUTOFDO_CLANG`。
- [x] **配套 Addon 控制面**：支持逐页/批量切换、算法选择、回收控制权、压力阈值、启停和 Scene 数据显示。
- [x] **保留存储与稳定性补丁**：F2FS、UFS、SSG、alarmtimer、PCIe PME、TCP `kfree_rcu` 等修复。
- [x] **保留网络增强**：BBRv3、TCP Brutal、BetterNet 和 IPv6 NAT 相关配置。
- [x] **保留安全与模块兼容**：CFI、SCS、双 OEM 公钥和独立 transport 表；PGO/BOLT 仅保留历史构建脚本。

### 详细说明

- **Memcomp 执行路径**：同步批量只使用一个共享回收上下文，不再维护 `fill/busy` 和 `flush_work()`。`memcomp_deferred` 缩减到 208 B。
- **原厂兼容**：`scan_control` 恢复 128 B，`android_vendor_data1` 回到偏移 120；补齐 9 个 MGLRU/回收 hook、`isolate_folio` 和 `ufshcd_dealloc_host`，不修改 `swap_info_struct`，保持厂商模块 CRC 一致。
- **双构建**：AutoFDO 版使用 ThinLTO + AutoFDO，对照版只关闭 `CONFIG_AUTOFDO_CLANG`；两版 `vmlinux.symvers` 完全一致。
- **Addon**：可切 Zstd/LZ4、逐页/8 页批量、自动/内核/模块控制权，调整水位、PSI/CPU 阈值和冷却时间，并查看 OSense/Nirvana 状态；Scene 已适配 Memcomp 数据。
- **存储与稳定性**：F2FS、UFS、SSG、alarmtimer、PCIe PME、TCP `kfree_rcu` 等原有修复保留。
- **网络**：BBRv3、TCP Brutal、BetterNet、IPv6 NAT 等增强保留，默认拥塞控制仍为 `cubic`。

## 架构

<img src="assets/memcomp-reclaim-architecture-pulse-stable-1215.svg" alt="Pulse Kernel Memcomp 回收架构" width="100%">

当系统内存开始紧张时，Pulse 会先选择合适的后台应用，再决定怎么压缩和回收：

- **逐页同步**：默认模式，处理最直接，适合日常稳定使用。
- **8 页同步批量**：一次处理一小批页面，减少重复准备工作；需要在 Addon 中手动切换。

请求结束时，本批数据已经完成压缩和存储。

## Memcomp 6.1 与上游的区别

<details>
<summary>展开查看移植差异</summary>

上游 [nakixii/memcomp](https://github.com/nakixii/memcomp) 面向 Linux 6.11 / 6.12。Pulse 的 6.1 版本单独维护在
[ltcdz5/memcomp `port/6.1-sm8650`](https://github.com/ltcdz5/memcomp/tree/port/6.1-sm8650)。

| 项目 | 上游 | Pulse Stable 1215 |
|---|---|---|
| 系统版本 | Linux 6.11 / 6.12 | Linux 6.1.157 |
| 压缩方式 | 同步或异步压缩器 | 以同步路径为主 |
| 批量处理 | 前台异步批量，最多 32 页 | 可选 8 页同步批量 |
| 后台任务 | 由压缩后端驱动 | 不依赖后台软件 worker |
| 厂商兼容 | 修改 `swap_info_struct` 增加字段 | 使用独立映射表，不改原厂结构体 |
| Zstd | 1.5.x | 1.6.0，默认负档 |

</details>

## 下载

| 文件 | 用途 |
|---|---|
| [AutoFDO AK3](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/download/pulse-stable-1215/Pulse2-AK3-RMX3888-17.0.0.120-pulse-stable-1215-afdo.zip) | **推荐**；ThinLTO + AutoFDO |
| [ThinLTO AK3](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/download/pulse-stable-1215/Pulse2-AK3-RMX3888-17.0.0.120-pulse-stable-1215-thinlto.zip) | 对照构建；只关闭 AutoFDO |
| [附加模块 1.9.4](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/download/pulse-stable-1215/Pulse-Kernel-Addon-v1.9.4.zip) | KernelSU / APatch 控制模块与 WebUI |
| [完整源码](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/download/pulse-stable-1215/source-pulse-stable-1215.tar.gz) | 内核、厂商源码、配置、profile、补丁和构建脚本 |
| [校验值](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/download/pulse-stable-1215/SHA256SUMS) | 全部 Release 附件 SHA-256 |

[查看完整 Release](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse-stable-1215)

## 三步安装

1. **备份 boot**：保存当前活动槽的 `boot_a` 或 `boot_b`，确认设备已解锁并具备 KernelSU / APatch root。只操作当前活动槽的 `boot_a` 或 `boot_b`，不要刷写其他分区。

2. **刷入 AK3**：优先使用 AutoFDO 包；Kernel Flasher、Recovery 或 AK3 管理器均可。安装器只写当前目标槽，并在写后回读校验。

3. **安装附加模块**：启用支持 ColorOS `my_stock` 的元模块后，刷入 `Pulse-Kernel-Addon-v1.9.4.zip`，重启并打开模块 WebUI。

启动失败时，用备份的 boot 写回当前活动槽；能进入 fastboot 时也可在 fastboot 中只刷回原厂 `boot_a` / `boot_b`。回滚同样只操作活动槽。

刷入后可核对：

```sh
adb shell uname -v      # 应包含 #95-pulse-stable-1215
adb shell uname -r      # 6.1.157-android14-11-o-gdb34703cc893
adb shell getprop sys.boot_completed
```

<details>
<summary>手动 dd 安装</summary>

```sh
slot=$(adb shell getprop ro.boot.slot_suffix | tr -d '\r')
test -n "$slot" || exit 1
adb push boot-pulse2-afdo-pulse-stable-1215-full.img /data/local/tmp/ || exit 1
adb shell "su -c 'dd if=/data/local/tmp/boot-pulse2-afdo-pulse-stable-1215-full.img of=/dev/block/by-name/boot${slot} bs=4M conv=fsync'" || exit 1
adb shell "su -c 'sha256sum /dev/block/by-name/boot${slot}'"
```

AutoFDO 完整 boot SHA-256：
`8d918edb61609c53636ec2253b706438be82e9950e80176a85385ed17ae4c512`

</details>

<details>
<summary>启动失败时回滚</summary>

把刷前备份的 boot 写回当前活动槽。只操作 `boot_a` / `boot_b`，不要碰 `init_boot`、`vendor_boot` 或其他分区。把下面命令中的备份文件名替换为实际备份：

```sh
slot=$(adb shell getprop ro.boot.slot_suffix | tr -d '\r')
test -n "$slot" || exit 1
adb push boot-backup.img /data/local/tmp/ || exit 1
adb shell "su -c 'dd if=/data/local/tmp/boot-backup.img of=/dev/block/by-name/boot${slot} bs=4M conv=fsync'" || exit 1
```

如果无法进入系统但能进入 fastboot，可在 fastboot 中只刷回对应活动槽的原厂 boot；进入 Recovery 时也只选择当前活动槽的 `boot_a` / `boot_b` 恢复。

</details>

## 验收基线

Pulse Stable 1215 已完成发布前检查：

| 项目 | 结果 |
|---|---|
| 内核构建 | AutoFDO 与 ThinLTO 均构建成功，功能配置一致 |
| 回收功能 | 逐页、8 页批量、尾批和双向切换通过；32 页批量仅为 QEMU 回归项 |
| 厂商兼容 | 490 项静态模块样本（488 个常规厂商模块 + 同树 `rfkill.ko`、`libarc4.ko`）依赖与 CRC 门禁通过 |
| 系统兼容 | 原厂关键结构、导出符号和模块 CRC 边界已核对 |
| 日常稳定性 | 按当前构建和功能检查，理论上可稳定日用 |

交付的 boot 默认逐页同步，可在 Addon 中切换到 8 页同步批量；32 页批量仅作为 QEMU 回归项，不是本版交付上限。

更完整的测试记录、文件哈希和限制说明见 [Pulse Stable 1215 验证](VERIFY-pulse-stable-1215.md)。

## Pulse Kernel Addon

Addon 1.9.4 与内核分开安装。它不只是显示器：负责切换压缩执行方式、选择算法、控制主动回收，并确认厂商策略是否真正生效。

| 界面 | 实际作用 |
|---|---|
| <img src="assets/addon-overview.png" width="220" alt="内存概览与主动回收摘要"> | **内存概览**<br>显示已用/总容量、内存与 CPU PSI，以及主动回收当前由谁控制、累计动作与有效次数、累计释放、累计扫描和运行时间。 |
| <img src="assets/addon-memcomp.png" width="220" alt="Memcomp 压缩池统计"> | **Memcomp 压缩数据**<br>查看压缩池效率、压缩前数据、压缩后数据和压缩池实际占用；展开后可见回收与错误计数。Scene 已适配 Memcomp 数据显示。 |
| <img src="assets/addon-controls.png" width="220" alt="执行方式、压缩算法和回收控制权"> | **压缩设置**<br>切换逐页同步/8 页同步批量、Zstd/LZ4 和自动/内核/模块控制权。执行方式即时生效，压缩算法下次重启生效；回收控制权与压缩执行方式相互独立。 |
| <img src="assets/addon-guard.png" width="220" alt="OSense 与 Nirvana 屏蔽状态"> | **厂商内存管理屏蔽**<br>确认 OSense、Nirvana 两份配置是否真正覆盖成功。覆盖依赖支持 `my_stock` 的元模块；只屏蔽冲突部分，保留必要的交换、相机缓存和后台排名。 |
| <img src="assets/addon-reclaim.png" width="220" alt="主动回收参数、按钮、趋势图和日志"> | **主动回收控制**<br>调整触发水位、PSI 阈值、单次回收量、冷却时间、CPU 忙闸门和最小 anon；支持启停、立即检查、重启控制器。趋势图同时显示内存占用、内存/CPU PSI 和本次新增动作，回收日志可一键复制。 |
| <img src="assets/addon-about.png" width="220" alt="内核版本、模块版本和更新检查"> | **关于与更新**<br>分别显示内核版本和 Addon 版本，提供 GitHub、酷安和项目地址链接；检查更新会读取 GitHub Releases，并显示最新发布内容。 |

<sub>图片数据仅供参考，实际数值和可用选项以设备当前状态为准。</sub>

[界面分板块说明](addon-v1.9.4/WEBUI.md) · [Addon 说明](addon-v1.9.4/README.md) · [验证记录](VERIFY-addon-v1.9.4.md) · [模块下载](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/download/pulse-stable-1215/Pulse-Kernel-Addon-v1.9.4.zip)

## 源码与构建

本仓库保留可复现的构建输入、设备适配说明和每个公开版本的验证记录：

- [Pulse Stable 1215 构建输入](source-pulse-stable-1215/README.md)
- [memcomp 6.1 移植 fork](https://github.com/ltcdz5/memcomp/tree/port/6.1-sm8650)
- [OKI 6.1.157 设备适配经验](OKI-6.1.157-PORTING.md)
- [Release 说明](RELEASE-pulse-stable-1215.md)
- [历史资料索引](ARCHIVE.md)
- [历史版本](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases)

## 兼容性与注意

- 目标设备：`真我gt5pro / RMX3888 / SM8650 / ColorOS 17 .120`。
- 系统识别用的内核版本号保持不变，避免厂商模块找不到对应内核。
- zram / zswap 被移除；依赖它们的厂商模块不会加载。
- 有些内存工具会把压缩页显示成仍驻留，判断实际回收效果应看 RSS、Memcomp 和 Addon 统计。
- 多个模块提供同名 `my_stock/etc/extension/*.xml` 时可能发生共存冲突。
- AVB 元数据沿用底包结构；这不代表原厂签名认证。
- 可能和各种内存优化模块冲突。

## 来源与许可

- 内核基线：[OnePlusOSS SM8635](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635)（GPL-2.0）
- Memcomp 上游：[nakixii/memcomp](https://github.com/nakixii/memcomp)（GPL-2.0）
- 设备适配参考：[cctv18/oppo_oplus_realme_sm8650](https://github.com/cctv18/oppo_oplus_realme_sm8650) 及 [PR #85](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85)
- zsmalloc 直接写入：[Sergey Senozhatsky PATCH v9 14/19](https://lists.openwall.net/linux-kernel/2025/02/27/414)
- 厂商内存策略屏蔽参考：[嘟嘟斯基（helloklf）](https://github.com/helloklf) 的 Scene Swap Controller
- Memcomp 监控参考和个别移植修复：[ferstar/kernel_manifest](https://github.com/ferstar/kernel_manifest)（GPL-2.0）
- AK3 模板：[osm0sis/AnyKernel3](https://github.com/osm0sis/AnyKernel3)

原创内核补丁、脚本、模块与文档按 **GPL-2.0-only** 提供，见 [LICENSE](LICENSE) 与 [NOTICE](NOTICE)。

<div align="center">

**Pulse Kernel · Built for GT5 Pro**

</div>
