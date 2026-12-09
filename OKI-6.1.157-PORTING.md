# OKI 6.1.157 设备适配经验

以 OnePlus Nord 5 官方公开源码为基线，适配真我 GT5 Pro（SM8650 / ColorOS 17）的实践记录，供其他同平台 OKI 6.1.157 机型自编内核时参考。

本文只讨论设备适配、构建及厂商模块兼容，**不要求移植 Memcomp，也不是跨机型刷写指南**。不同机型、固件的配置、KABI、证书与模块依赖可能不同，应以目标设备的原厂数据为准。

## 1. 源码与构建基线

| 项目 | 本机实测环境 |
| --- | --- |
| 设备 | Realme GT5 Pro / RMX3888 / RE5C37 |
| SoC | SM8650 (pineapple) |
| 系统 | ColorOS 17 / Android 17；后续验证固件 RMX3888_17.0.0.120(CN01) |
| 原厂内核 | `6.1.157-android14-11-o-gdb34703cc893` |
| 公开源码分支 | `oneplus/sm8635_b_16.0.0_nord_5` |
| 工具链 | Android Clang / LLD 17.0.2（r487747c） |

官方源码：

- [OnePlusOSS 内核源码](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635/tree/oneplus/sm8635_b_16.0.0_nord_5)
- [OnePlusOSS 厂商模块及设备树源码](https://github.com/OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_sm8635/tree/oneplus/sm8635_b_16.0.0_nord_5)

Nord 5 使用 SM8635，但这套 6.1.157 源码可作为 SM8650 设备适配的参考基线；不能假定 Nord 5 的配置、结构体布局或厂商模块与目标机一致。

先备份目标设备的原厂 boot、vendor_boot，并保留当前固件对应的 vendor_dlkm / system_dlkm 模块、原厂配置及版本串。建议先构建不含额外功能补丁的基线，完成设备适配后再加入其他改动。

构建时保留厂商源码目录与内核树引用的符号链接关系。已有源码包使用 Android Clang/LLD 17.0.2，包含最终配置、构建脚本和所需厂商源码（cpu、storage、synchronize、oplus_resctrl 等）。在支持符号链接的 Linux 文件系统中解包。具体目录布局与构建命令可参考 [源码说明](source-r45/README.md)，不要直接照搬其中的 Memcomp 配置。

## 2. 早期黑屏 / Bootloop：优先排查 KABI 与重复导出

参考 [cctv18 PR #85](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85)，先核对两项关键差异。

### 2.1 重复导出 test_task_ux

检查 `block/blk-mq.c` 中的 `EXPORT_SYMBOL_GPL(test_task_ux);` 是否与目标固件的 `vendor_boot` 第一阶段模块（如 `oplus_bsp_task_sched.ko`）重复导出。

PR #85 在一加 12 上通过移除内核侧冲突导出解决对应问题，并对构建后 Image 进行符号校验。其他设备应先确认实际冲突，不应一律删除同名函数或任意导出符号。

### 2.2 task_struct KABI 槽位

Nord 5 的公开树使用 SLIM_SCHED，而 GT5 Pro 原厂配置使用 HMBIRD_SCHED。两者在 `include/linux/sched.h` 的 `struct task_struct` 中对 KABI 预留槽位的使用不同。

Nord 5 原始 SLIM_SCHED 布局：

| 槽位 | 原始用途 | GT5 Pro 适配方案 |
| --- | --- | --- |
| 1 | saved_state | saved_state |
| 2 | sched_prop | dmabuf_info |
| 3 | scx | sched_prop |
| 4 | dmabuf_info | scx |

GT5 Pro 原厂预编译模块依赖 slot 2 的 dmabuf_info 布局。仅处理 test_task_ux 冲突仍可能在第一阶段硬挂死。

本机验证的槽位调整：

```c
ANDROID_KABI_USE(1, unsigned int saved_state);
ANDROID_KABI_USE(2, struct task_dma_buf_info *dmabuf_info);
#ifdef CONFIG_SLIM_SCHED
    ANDROID_KABI_USE(3, unsigned long sched_prop);
    ANDROID_KABI_USE(4, struct sched_ext_entity *scx);
#else
    ANDROID_KABI_RESERVE(3);
    ANDROID_KABI_RESERVE(4);
#endif
```

这是局部布局示例，不是完整 sched.h 补丁。其他机型应核对自身厂商模块实际依赖的布局，不能仅根据内核版本或 SoC 判断。

### 2.3 本机对照验证（2026-11-23）

| 测试 | 结果 |
| --- | --- |
| 原厂 boot 直接 RAM 引导 | 正常 |
| 原厂内核经相同脚本重新打包 | 正常 |
| 原厂内核补零至自编 Image 尺寸后重新打包 | 正常 |
| 自编 6.1.157，仅处理 test_task_ux，不调整槽位 | 黑屏、USB 不枚举 |
| 上一组再删一个导出符号 | 同样黑屏 |
| 补上 KABI 槽位对齐 | 正常进入系统，boot_completed=1 |

上述对照将本次黑屏问题定位到内核侧；槽位修复后恢复启动。并不意味着所有黑屏均由此引起，也不意味着所有厂商模块都已兼容。

详细过程：[本人在 PR #85 的独立复现与真机验证](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85#issuecomment-7101371967)。

## 3. 能开机但 Wi-Fi / 蓝牙 / 移动网络异常

### 3.1 保持目标设备原厂内核版本串

GT5 Pro 原厂 `/system_dlkm/lib/modules/` 目录按 kernel release 组织，加载流程依赖 `uname -r`。

本机使用：

```text
6.1.157-android14-11-o-gdb34703cc893
```

对应构建配置：

```text
CONFIG_LOCALVERSION="-android14-11-o-gdb34703cc893"
```

最终以实际生成的 kernel release 为准，留意自动附加的 Git 后缀。其他设备必须替换成自己原厂版本串，不能照抄 GT5 Pro 的值。本机早期实测追加自定义后缀后，rfkill、tipc 等 GKI 模块无法正常定位，网络功能异常。

原始记录：[早期 Pulse README 的版本命名及模块加载修复](https://github.com/ltcdz5/gt5pro-pulse-kernel/blob/e70893c6bce532f0f4b9fb69b81bb8c9c85d2f26/README.md)。

### 3.2 OEM 模块签名公钥

即使版本串、符号和 CRC 均正确，原厂 GKI 模块仍可能因签名信任问题无法加载或被 GKI 保护导出限制。

本机通过在构建中引入原厂模块对应的公开证书，并使 `CONFIG_SYSTEM_TRUSTED_KEYS` 指向证书列表解决该问题。GT5 Pro 的 .120 固件引入了另一张 OEM 公钥，后续构建同时保留旧、新两张公钥。

参考 [R45 证书与构建说明](source-r45/README.md#证书) 及其中的 cert_gate.sh。它检查构建输入和 Image 内证书列表；本机两张证书的记录为 2714 字节。该长度不是其他设备的通用标准。

这里讨论的是公开的模块签名验证证书，不需要 OEM 私钥，也不等于通过原厂 AVB 校验；不要用关闭签名验证或强制加载模块来替代兼容性修复。

## 4. 厂商模块兼容性检查

仅编译成功或进入桌面不足以证明适配完成。建议逐项核对：

| 检查对象 | 检查内容 |
| --- | --- |
| vendor_boot | 第一阶段模块所需导出、重复导出、CRC、结构体布局 |
| vendor_dlkm | 同上，特别是调度、存储与厂商内存管理相关模块 |
| system_dlkm | 版本目录、GKI 保护导出、签名信任、CRC |
| 内核构建输出 | 最终 .config、kernel release、vmlinux.symvers、证书及 Image |

按目标固件提取模块的未定义符号及 `__versions`，与新内核的导出、CRC 和其他提供依赖的模块比较。对于缺失符号，先确定是否为真正缺失、原有缺失或由本次修改新引入。CRC 一致不代表结构体布局、接口语义和功能全部正确。

**本机后续记录**：[R91 验证](VERIFY-pulse2-r91.md#闸门) 对 vendor_boot（490）、vendor_dlkm（439）、system_dlkm（60）中的模块分别检查，CRC 失配为 0，既有缺失计数为 28 / 28 / 0，无新增。相对更早的基线仍有 Zstd 升级引入的 10 个 CRC 变化；不能理解成所有导出和所有厂商模块均与原厂完全一致。

### 已知限制：HMBIRD 与 SLIM_SCHED

在 PR #85 讨论时，公开的相关 6.1.157 源码使用 SLIM_SCHED，GT5 Pro 的 HMBIRD 相关接口并未完整提供。已知缺少部分 HMBIRD / lru_gen 导出，以下三个厂商模块未能加载：

- `oplus_bsp_sched_ext.ko`
- `oplus_bsp_game_opt.ko`
- `oplus_bsp_mm_ermreclaimd.ko`

这不妨碍当时的基本启动验证，但可能影响厂商调度、游戏优化与内存管理功能，不应宣称完整保留原厂功能。后续若有对应的官方源码，应重新检查与适配。

参考：[PR 作者对 ColorOS 17 兼容边界的回复](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85#issuecomment-7102694035)。

## 5. 建议的适配顺序及验收

1. 确定目标固件的版本串、原厂配置、模块集合、证书及可用回退镜像。
2. 使用匹配的公开内核与厂商源码构建最小基线，先处理构建错误、重复导出及 KABI 布局差异。
3. 核对三个模块来源、符号、CRC、版本串与证书；通过后再打包目标设备自己的 boot。
4. 如果设备支持且 Bootloader 已解锁，优先以 fastboot boot 做临时引导验证。若失败，先用原厂镜像与相同打包流程作对照，不要连续叠加大量无关补丁。
5. 进入系统后验证 `sys.boot_completed`、内核版本、模块加载情况、dmesg、Wi-Fi、蓝牙、移动网络实际流量、存储、相机、充电与休眠。通过必要的真机及重启验证后，才开始引入额外内核功能。

原厂镜像备份和回退能力应始终保留。本仓库现有 boot / AK3 产物只针对已验证的 GT5 Pro 固件，其他机型不要直接刷入。临时引导成功、CRC 闸门通过和短时功能验收都不是长期稳定性保证。

## 6. 参考与致谢

- [cctv18/oppo_oplus_realme_sm8650 PR #85](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85)：6.1.157 构建支持、重复导出修复、KABI 对齐与社区实测。感谢 RamuSriram、fatalcoder524 及相关贡献者。
- [GT5 Pro 独立实测讨论](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85#issuecomment-7101371967)：本文早期黑屏排查的原始记录。
- [源码构建与 OEM 证书说明](source-r45/README.md)、[模块验收记录](VERIFY-pulse2-r91.md)：后续验证参考，本文不绑定具体发布版本。
- 如需进一步移植 Memcomp，另见 [6.1 移植说明](https://github.com/ltcdz5/memcomp/blob/port/6.1-sm8650/PORTING-6.1.md) 与 [补丁目录](https://github.com/ltcdz5/memcomp/tree/port/6.1-sm8650/patches/6.1)。

本文为个人设备适配经验记录，并非官方指南。其他设备未在本项目中验证，具体实现仍需以目标固件为准。
