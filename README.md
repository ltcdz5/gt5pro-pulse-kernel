<div align="center">

<img src="assets/pulse-kernel-banner.svg" alt="Pulse Kernel for Realme GT5 Pro" width="100%">

### 面向真我 GT5 Pro 的 Android 内核与配套控制模块

[![Latest release](https://img.shields.io/github/v/release/ltcdz5/gt5pro-pulse-kernel?style=flat-square&label=release&color=2f81f7)](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/latest)
[![Stars](https://img.shields.io/github/stars/ltcdz5/gt5pro-pulse-kernel?style=flat-square&color=2f81f7)](https://github.com/ltcdz5/gt5pro-pulse-kernel/stargazers)
![Linux 6.1.157](https://img.shields.io/badge/Linux-6.1.157-111827?style=flat-square&logo=linux&logoColor=white)
![Android 17](https://img.shields.io/badge/Android-17-3ddc84?style=flat-square&logo=android&logoColor=white)
![License](https://img.shields.io/badge/license-GPL--2.0--only-22c55e?style=flat-square)

[下载](#下载) · [安装](#安装与回退) · [验证](#验证与边界) · [源码](#源码与许可) · [Releases](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases)

</div>

---

## 项目简介

Pulse Kernel 面向真我 GT5 Pro（RMX3888 / SM8650），在 Linux 6.1.157 上集成 Memcomp、主动回收、调度优化和配套控制模块。

当前正式版：**[Pulse Stable 1231](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse-stable-1231)**，构建号 **#65**。

- [完整发布说明与校验值](RELEASE-pulse-stable-1231.md)
- [源码、署名与重建方法](SOURCE-pulse-stable-1231.md)
- [验证结果与已知边界](VERIFY-pulse-stable-1231.md)

> [!IMPORTANT]
> 已验证组合：**ColorOS 17 `RMX3888_17.0.0.120(CN01)`**。本版仅通过 boot 更新内核，并以内嵌差分替换优化 WALT，不修改 `vendor_boot`。只验证了该固件的原厂 `sched-walt.ko`；原件不匹配会中止模块加载，不能自动回退原件。
>
> 刷前请核对固件、备份实际目标槽完整 boot，并确认能自行恢复。不要带修改镜像回锁。

## Stable 1231 相比 Stable 1215

- **Memcomp 与压缩池**：修正 MSB 批处理预算和结算、缺页读回、共享内存及写回失败清理；优化 zsmalloc 无 swap 时的碎片整理。支持逐页同步和 8 页同步批量，可在 Addon 中选择。
- **主动回收**：优化候选扫描、分段复查、前台保护、冷却与拒绝统计，减少提前清理并改善回收时机。
- **EEVDF 与调度**：移植 [Alioth_Kernel](https://github.com/shore0227/Alioth_Kernel) 的 EEVDF 适配，修正虚拟时间、权重变更、迁移成本与负载均衡，精简单次选取中的重复计算。尝试优化游戏表现，实际响应依游戏、配置和负载而定。
- **WALT 与风驰联动**：减少跨统计窗口的重复写入；修正调频缓存、上下限同步及失败重试。通过 Module overlay 在启动时校验原件、还原优化模块并正常加载。保留 WALT 与 SCX 的联动及厂商热控、频限。适配 Alioth 的 `sched_ext`、BPF 和 `game_opt`；风驰实机接管请自行测试。
- **显示**：BOE ILI7838E 默认在 150 ms 内过滤重复的相同非零亮度请求，可能降低自动亮度调节开销，可设为 0 关闭过滤。
- **Addon 1.9.11**：完善控制权切换、回滚、卸载恢复和次级小额回收，优化后台策略与 WebUI 窄屏显示，并精简模块简介。没有全局关闭 4010、4012；策略覆盖依赖支持 `my_stock` 的元模块。
- **编译与配置**：Android Clang 20.0.0 r547379、ThinLTO、全局 O2，无 AutoFDO；启用 RCU lazy，精简部分调试检查。**这些设置涉及安全取舍，详见发布说明。**

完整逐项变化、安装条件和已知限制以 [发布说明](RELEASE-pulse-stable-1231.md) 为准。

## 下载

以下链接在正式发布后指向 `pulse-stable-1231`：

| 文件 | 用途 |
|---|---|
| [AK3 安装包](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/download/pulse-stable-1231/Pulse2-AK3-RMX3888-17.0.0.120-pulse-stable-1231.zip) | 内含完整 boot；沿用已有准刷条件，不自动备份 |
| [完整 boot](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/download/pulse-stable-1231/boot-pulse-stable-1231-full.img) | 手动安装或核对；只写已确认的目标 boot 分区 |
| [裸 Image](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/download/pulse-stable-1231/Image-pulse-stable-1231) | 与 boot 对应，勿直接刷分区 |
| [Addon 1.9.11.2](https://release-assets.githubusercontent.com/github-production-release-asset/1469981241/e3312a12-6819-4520-976e-02c2294d6cb4?sp=r&sv=2018-11-09&sr=b&spr=https&se=2026-12-31T03%3A27%3A55Z&rscd=attachment%3B+filename%3DPulse-Kernel-Addon-v1.9.11.2.zip&rsct=application%2Foctet-stream&skoid=96c2d410-5711-43a1-aedd-ab1947aa7ab0&sktid=398a6654-997b-47e9-b12b-9515b896b4de&skt=2026-12-31T02%3A27%3A38Z&ske=2026-12-31T03%3A27%3A55Z&sks=b&skv=2018-11-09&sig=xDMQJl%2FzEQXTz9Q0GSP9i12eGL9MgeKPGkF12014pqU%3D&jwt=eyJ0eXAiOiJKV1QiLCJhbGciOiJIUzI1NiJ9.eyJpc3MiOiJnaXRodWIuY29tIiwiYXVkIjoicmVsZWFzZS1hc3NldHMuZ2l0aHVidXNlcmNvbnRlbnQuY29tIiwia2V5Ijoia2V5MSIsImV4cCI6MTc5ODY4NDM1OCwibmJmIjoxNzk4Njg0MDU4LCJwYXRoIjoicmVsZWFzZWFzc2V0cHJvZHVjdGlvbi5ibG9iLmNvcmUud2luZG93cy5uZXQifQ.b2nbVDVHAM1qiCIFcTOuLNR9gRvRIoOFnOffGCcqpNY&response-content-disposition=attachment%3B%20filename%3DPulse-Kernel-Addon-v1.9.11.2.zip&response-content-type=application%2Foctet-stream) | 可选控制模块与 WebUI |
| [对应源码](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/download/pulse-stable-1231/source-pulse-stable-1231.tar.gz) | 内核、厂商源码、WALT、Addon、配置和重建脚本 |
| [SHA256SUMS](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/download/pulse-stable-1231/SHA256SUMS) | 全部附件校验值 |

## 安装与回退

1. 核对机型、固件、附件 SHA-256，备份实际目标槽的原厂完整 boot，确认可以进入 fastboot 恢复。
2. AK3 和完整 boot 二选一。AK3 需要 root、Android 17、Oplus 平台、RMX3888、可识别槽位及目标内核至少 Linux 6.1.157。未知 boot 摘要仅警告，OTA 状态不明时请勿安装。
3. 手动安装只把完整 boot 写入已核实的 `boot_a` 或 `boot_b`，不要写 `init_boot`、`vendor_boot`、`vbmeta` 或 super。
4. 开机后核对 `uname -v` 包含 `#65 SMP PREEMPT`。按需安装 `Pulse-Kernel-Addon-v1.9.11.zip` 并重启；使用厂商策略覆盖前确认元模块提供 `my_stock` 挂载。

**回退**：停用或卸载新加模块，恢复实际写入槽位刷前备份的完整 boot。WALT 差分随内核移除，不需要单独刷模块；回退内核不会撤销 Addon 配置。写入或回读失败时不要重启，先恢复备份。

## 验证与边界

- 同一 #65 完整 boot 已在 RMX3888 `.120` 启动，核验 WALT、BTF、MSB 和内核主动回收；启动初期为 UAG，约两分钟后四域均为 WALT。未做刷后整槽回读。
- 《崩坏：星穹铁道》两轮记录平均 59.760、59.861 FPS，JANK 为 0、1 次，均无 BigJANK。测试场景和电量未严格配平，不等于稳定收益承诺。
- QEMU 调度、压缩模式切换、主动回收和打包写回读取通过；核对 15,645 项导出及 7 个厂商模块 1,090 项 CRC。虚拟机结果不替代真机温控、功耗和长期稳定性。
- 最新 Addon 的控制器核心沿用已审版本，本次仅修正 WebUI 窄屏样式、模块简介及说明，未在真机重新安装验证新包。最新 AK3 只改名称、摘要、说明与内嵌 boot，准刷条件未改。

详见 [验证记录](VERIFY-pulse-stable-1231.md)。

## 源码与许可

- [Stable 1231 源码与重建](SOURCE-pulse-stable-1231.md)
- [历史 Stable 1215](RELEASE-pulse-stable-1215.md) · [历史预发布 #59](RELEASE-pulse-eevdf-alioth-59.md)
- [memcomp 6.1 移植 fork](https://github.com/ltcdz5/memcomp/tree/port/6.1-sm8650)
- [OKI 6.1.157 设备适配经验](OKI-6.1.157-PORTING.md) · [历史资料索引](ARCHIVE.md)

特别感谢 [shore0227/Alioth_Kernel](https://github.com/shore0227/Alioth_Kernel) 开源的 EEVDF、sched_ext、BPF 和 game_opt 实现，感谢 [brokestar233](https://github.com/brokestar233/android_kernel_common_oneplus_sm8650) 提供 Module overlay 参考，也感谢 realme、OnePlusOSS、Linux、Android Common Kernel、sched_ext、nakixii/memcomp、[osm0sis/AnyKernel3](https://github.com/osm0sis/AnyKernel3) 及其他上游贡献者。

本版所有移植内容均在仓库及源码包内注明来源和原作者。如果漏标，请通过 Issue 联系补充。Pulse 自有代码按 GPL-2.0-only 提供；第三方保留原署名及各自文件许可。

<div align="center">

**Pulse Kernel · Built for GT5 Pro**

作者：**ltcdz5** · [酷安主页 @天玑1100逆天功耗](https://www.coolapk.com/u/22591431)

</div>
