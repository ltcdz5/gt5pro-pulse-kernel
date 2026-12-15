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

## Pulse Kernel

Pulse Kernel 是为 **真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17）** 维护的 Android 内核项目，同时提供：

- 基于 Linux 6.1.157 的可编译内核与 boot/AK3 构建；
- 精简后的 Memcomp 内存压缩与主动回收执行路径；
- ThinLTO 与 ThinLTO + AutoFDO 双构建；
- 与原厂 KMI、回收 hook 和厂商模块布局的兼容补齐；
- 配套 KernelSU / APatch 控制模块、WebUI 和元模块挂载适配。

当前稳定版为 **Pulse Stable 1215**。

> [!IMPORTANT]
> 仅面向 `RMX3888 / SM8650 / ColorOS 17 RMX3888_17.0.0.120(CN01)`。
> 刷写前备份当前 `boot`，不要在未知固件或其他机型上直接使用。

## 核心能力

| 方向 | Pulse Stable 1215 |
|---|---|
| **内存回收** | Memcomp 默认 Zstd 逐页同步，可选 8 页同步批量；MGLRU 保持开启 |
| **执行架构** | 移除后台 workqueue 异步池；批量路径在单次扫描内完成 unmap、压缩与存储 |
| **原厂兼容** | `scan_control` 恢复 128 B，补齐 9 个 MGLRU/回收 hook、`isolate_folio` 和 UFS 兼容导出 |
| **编译优化** | Clang 17.0.2、ThinLTO、CFI、SCS、PGO/BOLT；AFDO 与 ThinLTO 只差 profile |
| **设备稳定性** | F2FS、UFS、SSG、alarmtimer、PCIe PME、TCP `kfree_rcu` 等修复保留 |
| **配套模块** | 单页 WebUI、主动回收控制、内存压缩统计、ColorOS 策略屏蔽、通用元模块挂载 |

## 架构

<img src="assets/memcomp-reclaim-architecture-pulse-stable-1215.svg" alt="Pulse Kernel Memcomp 回收架构" width="100%">

主动回收控制器依据压力事件、水位和 PSI/CPU 闸门选择冷后台 memcg。执行层保持两条简单路径：

- **逐页同步**：默认模式，direct reclaim / `MADV_PAGEOUT` 保持同步处理。
- **8 页同步批量**：一次扫描先 unmap 最多 8 页，再统一压缩和 zsmalloc 存储；不依赖后台 worker、异步池或 `flush_work()`。

本版 `memcomp_deferred` 为 **208 B**，`scan_control` 为 **128 B**；请求返回时，本批压缩数据已完成内存存储。

## Memcomp 6.1 移植

上游 [nakixii/memcomp](https://github.com/nakixii/memcomp) 面向 Linux 6.11 / 6.12。Pulse 的 6.1 移植单独维护在
[ltcdz5/memcomp `port/6.1-sm8650`](https://github.com/ltcdz5/memcomp/tree/port/6.1-sm8650)：

| 项目 | 上游 | Pulse Stable 1215 |
|---|---|---|
| 内核版本 | 6.11 / 6.12 | 6.1.157 |
| 执行后端 | `crypto_acomp`，可使用同步或异步实现 | 精简同步路径；软件 workqueue 异步和不可达 acomp 池已移除 |
| 执行模式 | 同步路径，以及异步压缩器可用时的前台批量异步 | 默认逐页同步；可选 8 页同步批量；无软件异步模式 |
| 批量方式 | 前台异步 batch 最多 32 页 | 同步 batch 使用 8 页，一次 unmap 后统一压缩和存储 |
| worker | 由 `crypto_acomp` 驱动，不使用软件 workqueue worker | 无软件 worker |
| kABI | `swap_info_struct` 增加字段 | 独立 transport 表，不改结构体，厂商 CRC 不变 |
| Zstd | 内核自带 1.5.x | 1.6.0，默认负档 |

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

Pulse Stable 1215 已完成构建、KMI、功能与模块边界核对：

| 门禁 | 结果 |
|---|---|
| AutoFDO QEMU | 逐页、8 页批量、尾批、32 页批量和双向切换全部回读 PASS |
| ThinLTO QEMU | 逐页与 8 页批量回读 PASS |
| KMI 布局 | `scan_control` 128 B，`android_vendor_data1` 偏移 120 |
| 导出符号 | 两版 15,639 行 `vmlinux.symvers` 完全一致 |
| 模块依赖 | 本次 490 项样本缺失 0、CRC 不符 0 |
| 稳定性 | 构建、功能与兼容门禁通过，理论上可稳定日用 |

详细日志、哈希和边界说明见 [Pulse Stable 1215 验证](VERIFY-pulse-stable-1215.md)。

## Pulse Kernel Addon

<table>
<tr>
<td width="38%" valign="top">
<img src="assets/addon-webui-pulse-stable-1215.png" alt="Pulse Kernel Addon 1.9.4 WebUI" width="100%">
<p align="center"><sub>Pulse Kernel Addon 1.9.4 · 内核控制 · 逐页同步</sub></p>
</td>
<td valign="top">

### 不是仪表盘，而是内核回收控制面

Addon 1.9.4 负责把内核能力变成可操作、可恢复、可观察的设备配置：

- **选择回收控制权**：自动、内核或 Addon；新内核直接使用内核主动回收控制器，旧内核才回退 daemon。
- **即时切换执行方式**：逐页同步与 8 页同步批量直接写入内核，压缩算法在下次启动生效。
- **约束回收行为**：水位、PSI、CPU 忙闸门、最小 anon、单次大小、冷却、窗口和次级回收层全部可配置。
- **管理厂商策略屏蔽**：确认 OSense / Nirvana 覆盖是否生效，而不只是展示已挂载文件。
- **执行控制操作**：启用/停用主动回收、立即检查、重启控制器、检查 Addon 更新。
- **闭环反馈**：动作数、有效次数、释放量、扫描数、PSI 趋势和回收日志用于判断控制是否有效。

监测数据只是反馈层；真正作用是决定 **谁回收、何时回收、回收多少、用哪种执行路径**。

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
- 内核 release string 固定为 `6.1.157-android14-11-o-gdb34703cc893`，用于保持 `/system_dlkm` 厂商模块查找一致。
- zram / zswap 关闭；依赖内核 zram API 的厂商模块不会加载。
- `mincore()` 会把压缩条目报告为驻留，判断回收应查看 RSS、Memcomp 和主动回收统计。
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
