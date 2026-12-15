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

- **内存压缩更直接**：减少后台压缩链路，把需要的工作放回回收请求本身完成。
- **日常切换更简单**：默认逐页同步，也可以手动切到 8 页批量；不需要额外守护进程。
- **安装和观察更方便**：配套 Addon 可以切换模式、控制主动回收、查看效果，并处理 ColorOS 内存策略干扰。

当前版本：**Pulse Stable 1215**。

> [!IMPORTANT]
> 仅面向 `RMX3888 / SM8650 / ColorOS 17 RMX3888_17.0.0.120(CN01)`。
> 刷写前备份当前 `boot`，不要在未知固件或其他机型上直接使用。

## 这套内核有什么

- **更简洁的压缩路径**：默认逐页同步，也可以切换 8 页同步批量；后台异步池已移除。
- **照顾厂商兼容**：按原厂布局补齐常用接口，尽量不影响原有厂商模块。
- **两种编译版本**：AutoFDO 和普通 ThinLTO，功能相同，可按实际体验选择。
- **配套控制模块**：不只会显示数据，还能切换执行方式、控制主动回收和确认厂商策略屏蔽状态。
- **保留原有优化**：F2FS、UFS、网络、CFI、SCS、PGO/BOLT 等已有改动继续保留。

## 架构

<img src="assets/memcomp-reclaim-architecture-pulse-stable-1215.svg" alt="Pulse Kernel Memcomp 回收架构" width="100%">

当系统内存开始紧张时，Pulse 会先选择合适的后台应用，再决定怎么压缩和回收：

- **逐页同步**：默认模式，处理最直接，适合日常稳定使用。
- **8 页同步批量**：一次处理一小批页面，减少重复准备工作；需要在 Addon 中手动切换。

两种模式都不依赖后台异步 worker。请求结束时，本批数据已经完成压缩和存储。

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

1. **备份 boot**：保存当前活动槽的 `boot_a` 或 `boot_b`，确认设备已解锁并具备 KernelSU / APatch root。

2. **刷入 AK3**：优先使用 AutoFDO 包；Kernel Flasher、Recovery 或 AK3 管理器均可。安装器只写当前目标槽，并在写后回读校验。

3. **安装附加模块**：启用支持 ColorOS `my_stock` 的元模块后，刷入 `Pulse-Kernel-Addon-v1.9.4.zip`，重启并打开模块 WebUI。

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

## 验收基线

Pulse Stable 1215 已完成发布前检查：

| 项目 | 结果 |
|---|---|
| 内核构建 | AutoFDO 与 ThinLTO 均构建成功，功能配置一致 |
| 回收功能 | 逐页、8 页批量、尾批、32 页批量和双向切换均通过回读 |
| 厂商兼容 | 本次检查的 490 项模块依赖均通过 |
| 系统兼容 | 原厂关键结构、导出符号和模块 CRC 边界已核对 |
| 日常稳定性 | 按当前构建和功能检查，理论上可稳定日用 |

更完整的测试记录、文件哈希和限制说明见 [Pulse Stable 1215 验证](VERIFY-pulse-stable-1215.md)。

## Pulse Kernel Addon

<table cellpadding="12">
<tr>
<td width="32%" valign="top">
<img src="assets/addon-webui-pulse-stable-1215.png" alt="Pulse Kernel Addon 1.9.4 WebUI" width="100%">
<p align="center"><sub>Pulse Kernel Addon 1.9.4 · 内核控制 · 逐页同步</sub><br><sub><strong>图片数据仅供参考</strong>，实际数值以设备为准</sub></p>
</td>
<td width="68%" valign="top">

### 不只是看数据，而是直接控制内核

打开这个页面，可以完成这些实际操作：

- **决定谁来回收**：选择自动、内核控制器或 Addon 控制器。
- **决定怎么压缩**：在逐页同步和 8 页批量之间即时切换。
- **决定什么时候回收**：设置内存水位、CPU 压力、最小后台占用和冷却时间。
- **管理厂商策略**：开启或确认 OSense、Nirvana 的内存管理屏蔽状态。
- **兼容 Scene 显示**：Scene 已适配 Memcomp 数据，可在现有场景工具中查看压缩状态。
- **马上执行**：启用或停用主动回收、立即检查、重启控制器。
- **判断有没有效果**：查看动作数、释放量、PSI 趋势和回收日志。

数据展示只是反馈，核心作用是控制 **谁回收、何时回收、回收多少、怎么压缩**。

</td>
</tr>
</table>

[Addon 说明](addon-v1.9.4/README.md) · [验证记录](VERIFY-addon-v1.9.4.md) · [模块下载](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/download/pulse-stable-1215/Pulse-Kernel-Addon-v1.9.4.zip)

## 源码与构建

本仓库保留可复现的构建输入、设备适配说明和每个公开版本的验证记录：

- [Pulse Stable 1215 构建输入](source-pulse-stable-1215/README.md)
- [memcomp 6.1 移植 fork](https://github.com/ltcdz5/memcomp/tree/port/6.1-sm8650)
- [OKI 6.1.157 设备适配经验](OKI-6.1.157-PORTING.md)
- [Release 说明](RELEASE-pulse-stable-1215.md)
- [历史版本](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases)

## 兼容性与注意

- 目标设备：`RMX3888 / SM8650 / ColorOS 17 .120`。
- 系统识别用的内核版本号保持不变，避免厂商模块找不到对应内核。
- zram / zswap 默认关闭；依赖它们的厂商模块不会加载。
- 有些内存工具会把压缩页显示成仍驻留，判断实际回收效果应看 RSS、Memcomp 和 Addon 统计。
- 多个模块提供同名 `my_stock/etc/extension/*.xml` 时可能发生共存冲突。
- AVB 元数据沿用底包结构；这不代表原厂签名认证。

## 来源与许可

- 内核基线：[OnePlusOSS SM8635](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635)（GPL-2.0）
- Memcomp 上游：[nakixii/memcomp](https://github.com/nakixii/memcomp)（GPL-2.0）
- 设备适配参考：[cctv18/oppo_oplus_realme_sm8650](https://github.com/cctv18/oppo_oplus_realme_sm8650) 及 [PR #85](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85)
- zsmalloc 直接写入：[Sergey Senozhatsky PATCH v9 14/19](https://lists.openwall.net/linux-kernel/2025/02/27/414)
- 厂商内存策略屏蔽参考：[嘟嘟斯基（helloklf）](https://github.com/helloklf) 的 Scene Swap Controller
- Memcomp 监控参考：[ferstar/kernel_manifest](https://github.com/ferstar/kernel_manifest)（GPL-2.0）
- AK3 模板：[osm0sis/AnyKernel3](https://github.com/osm0sis/AnyKernel3)

原创内核补丁、脚本、模块与文档按 **GPL-2.0-only** 提供，见 [LICENSE](LICENSE) 与 [NOTICE](NOTICE)。

<div align="center">

**Pulse Kernel · Built for GT5 Pro**

</div>
