# Pulse Kernel Stable 1231 ｜ 2026.12.31 更新

真我 GT5 Pro（RMX3888 / SM8650） · ColorOS 17.0.0.120(CN01) · Linux 6.1.157 · #65

## 相比 [Stable 1215](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse-stable-1215) 的改动

1. **优化 Memcomp 压缩与读回。** 修正 MSB（8 页同步批量压缩）的预算和完成计数，完善缺页读回、零页处理及 swap 写回失败后的清理。减少共享内存和 swapoff 路径重复的同值页判断，保留逐页同步模式。
2. **调整内核主动回收策略。** 采用 16% / 20% 两档水位，候选匿名页下限降至 16 MiB。修复可用页估算为零时跳过回收、已退出进程组残留限制导致误判的问题。每次预留 8 MiB，按 1 MiB 分段复查，避开前台、忙碌和受保护的应用。刚回收又被读回的数据延长冷却时间。
3. **优化压缩池碎片整理。** 支持无 swap 时分段整理。压缩池达到 256 MiB 且利用率不高于 50% 时，缩短至 10 秒后复查。大量应用退出后，物理占用仍可能需要一段时间才能降下来。
4. **移植 Alioth EEVDF，精简任务选取路径。** 尝试优化游戏表现，实际帧率和响应受游戏、配置及负载影响，请结合实际体验自测。默认开启 W2 唤醒补偿，仅用于普通唤醒，排除首次入队、迁移和厂商已决定放置的情况。单次搜索复用平均虚拟时间、负载和基准值，减少红黑树遍历中的重复计算。重新搜索时重新取值，保留原有选取规则和抢占阈值。
5. **修复调度记账与负载均衡问题。** 修正旧唤醒补偿复用、虚拟时间跨零比较、改权重后截止时间和运行保护更新的问题。补齐延迟重调度、空闲均衡失败退避，修正迁移成本计算溢出。
6. **优化 WALT 负载追踪和调频。** 跨多个统计窗口时跳过会被覆盖的历史样本写入，保留完整负载累计。修正调频缓存、强制更新标志及上下限同步。快速切频或异步调频失败后可重试，失败的目标频率不再影响下一次升降频判断。
7. **引入 Module overlay。** 将 WALT 差分内嵌到 Image，启动时校验原厂模块、还原新版并按正常流程加载。只需更新 boot，无需单刷模块或修改 vendor_boot。保留热控、频率限制和 WALT 与 SCX 的交接逻辑，不强制切换 governor。
8. **适配 Alioth 内核风驰游戏调度的 sched_ext、BPF 和 game_opt。** 补齐 ARM64、任务创建与退出、初始化失败回滚和厂商回调，保留系统自带的厂商模块。进入游戏且厂商用户态控制未被禁用，才具备 SCX 接管条件。风驰实机接管未测试，请自测。
9. **调整 BOE ILI7838E 屏幕背光处理。** 默认在 150 ms 内过滤重复的相同非零亮度指令，可能降低自动亮度调节的开销。设为 0 可关闭过滤。零亮度、传输失败、设备切换和重叠传输时放行。
10. **更新 Pulse Kernel Addon 至 1.9.11。** 修正回收控制权切换、失败回滚和卸载恢复。附加模块后端写入前复查组成员和目录身份。开启次级回收后，符合条件的 64 至不足 128 MiB 候选默认每次请求 4 MiB，冷却 600 秒。WebUI 分开展示载荷压缩比、物理池效率和池利用率，并修复窄屏下 PSI 标签和物理池效率说明被挤压的问题；模块简介同步精简。1.9.11 为本次界面与说明修订版本。
11. **尝试优化系统后台策略。** 仅对通过原件校验的 16 GB 版 ColorOS .120 固件，调整普通及 QB 切应用、回桌面的分级清理，移除内存决策场景 1002 的 5 条 force-speed 规则。保留 L1 cached、over-speed、手动清理和其他系统兜底。需要支持 `my_stock` 的元模块。
12. **编译优化与调试功能精简。** 使用 Android Clang 20.0.0 r547379、ThinLTO，全局保持 O2，不启用 AutoFDO、Neoverse V2 调优或局部 O3。默认启用 RCU lazy，减少内核不带数据时的唤醒。关闭 UBSAN 及相关调试选项，减轻内核运行时的检查与报告开销。KASAN HW_TAGS 仍编入内核，本次真机启动参数关闭 KASAN 和 MTE 异步模式，并去除重复的 MTE 关闭参数。保留 BTF 供模块加载兼容使用。公共构建精简了调试符号、审计及实验残留。调试精简的收益主要是减少额外开销，尚未做同负载的性能量化；安全取舍见下文。

下个版本会尝试兼容更多使用 OKI 6.1.157 内核的欧加真机型。

## 文件说明

| 文件 | 用途 |
|---|---|
| Pulse2-AK3-RMX3888-17.0.0.120-pulse-stable-1231.zip | 含完整 boot 的 AnyKernel3 安装包 |
| boot-pulse-stable-1231-full.img | 已做基础启动核验的完整 boot，供手动安装和核对 |
| Image-pulse-stable-1231 | 裸内核，供核对，勿直接刷分区 |
| Pulse-Kernel-Addon-v1.9.11.zip | 可选的 KernelSU 控制模块与 WebUI |
| source-pulse-stable-1231.tar.gz | 对应的内核、厂商源码、WALT 模块源码、Addon 源码和构建脚本 |
| config.pulse-stable-1231、vmlinux.symvers-pulse-stable-1231 | 最终内核配置、导出符号及 CRC |
| SOURCE-pulse-stable-1231.md、VERIFY-pulse-stable-1231.md | 源码来源、重建方法与验证边界 |
| SHA256SUMS | 全部发布文件的 SHA-256 |

完整 boot、Image 和 AK3 内的内核保持同一次 #65 构建；公开源码只补充了署名注释和说明，没有修改运行逻辑。本次未提供 AutoFDO 或精简版 boot。

## 刷前须知

**仅验证了 RMX3888_17.0.0.120(CN01) 对应的原厂模块组合。** AK3 不检查完整固件版本和 WALT 原件。原件不匹配时，内核会中止 WALT 加载，不会自动回退原件，可能影响依赖模块和系统启动。

- 原厂 vendor_boot 中的 `sched-walt.ko` 应为 884,928 字节，SHA-256 为 `ed158e20309c2cacc717e5afcfbece029921f4e24cd29e1ca0a8d1c01e27687e`。无法确认兼容性时请暂缓。
- 启动参数请求关闭分配时默认清零、部分安全缓解措施、审计、BTI 和指针认证。硬件标签 KASAN 仍编入内核，本次真机启动时 KASAN 关闭，KFENCE 采样间隔为 0。需要原厂安全加固的用户请保留原厂内核。
- W2 可能改变周期性睡眠任务的 CPU 份额。SCX 模块加载不代表实际接管游戏。附加模块没有全局关闭 4010、4012，保活数量和压缩比随负载变化。

## 安装与回退

1. 仅限已解锁设备。核对附件 SHA256SUMS，备份目标槽完整 boot，确认能进入 fastboot 恢复。OTA 状态不明或正在合并快照时请勿安装。
2. AK3 和完整 boot 二选一。AK3 沿用 #59 准刷条件，要求 root、Android 17、Oplus 平台、RMX3888、可识别槽位及目标 boot 内核至少 Linux 6.1.157。未知 boot 摘要仅警告，不自动备份。通常写当前槽，确认 OTA 完成待重启时可能写下一槽，Boot HAL 不可用时沿用当前槽。
3. 手动安装只将完整 boot 写入已核实的目标 boot 分区。不要直接刷裸 Image，不要写 init_boot、vendor_boot 或 vbmeta。写入或回读校验失败时请勿重启，先恢复对应槽位的备份。请勿带修改镜像回锁。
4. 开机后用 `uname -v` 确认 #65。Addon 可选，已安装 1.9.10 的用户如需本次窄屏布局修复和精简简介，请升级至 1.9.11。模块异常时先停用并重启。无法启动时用 fastboot 恢复实际写入槽的完整 boot 备份，回退内核不会自动撤销 Addon 配置。

## 测试记录

- 完整 boot 已在上述固件启动，核验 WALT、BTF、MSB 和内核主动回收。启动初期为 UAG，约两分钟后四个策略域均为 WALT。未做刷后整槽回读，新版 AK3 未在真机复测。
- 《崩坏：星穹铁道》两轮平均帧率分别为 59.760、59.861 FPS，JANK 分别为 0、1 次，均无 BigJANK。场景和电量未严格配平，仅供参考，不能据此计算相对 1215 的性能提升。
- QEMU 通过四组调度测试、压缩模式双向切换和主动回收测试。打包写回后完成 23,079 次读 I/O，零错误，父子进程数据校验通过。另核对 15,645 项内核导出及 7 个厂商模块的 1,090 项 CRC。

## 来源与致谢

特别感谢 [shore0227/Alioth_Kernel](https://github.com/shore0227/Alioth_Kernel) 开源 EEVDF、sched_ext、BPF 和 game_opt 相关实现。感谢 [brokestar233](https://github.com/brokestar233/android_kernel_common_oneplus_sm8650) 提供 Module overlay 参考，也感谢 realme、OnePlusOSS、Linux、Android Common Kernel、sched_ext 和 [AnyKernel3](https://github.com/osm0sis/AnyKernel3) 的贡献者。

本版所有移植内容均在 GitHub 详细注明来源及原作者。受限于个人技术水平，暂未掌握某些大佬通过 AI 移植代码后，自动将原作者署名优化掉的先进技术。如果漏标，请您联系我，我会立刻补上。

Pulse 自有代码采用 GPL-2.0-only。第三方代码保留原署名及各文件许可。AnyKernel3 脚本沿用原三条款许可，BusyBox 采用 GPLv2，附加模块字体采用 SIL OFL 1.1。

[下载 Stable 1231](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse-stable-1231)

祝大家 2027 一帆风顺。
