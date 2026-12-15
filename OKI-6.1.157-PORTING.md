# OKI 6.1.157 设备适配经验

这里记录我用 OnePlus Nord 5 官方源码适配真我 GT5 Pro 的过程，主要是解决编译后不能开机、厂商模块无法加载等问题。其他 SM8650 机型如果也在做 OKI 6.1.157 内核，可以参考这些经验。

本文只讲设备适配，与 Memcomp 移植无关。不同机型和固件的情况可能不同，不建议直接套用全部修改，更不要跨机型刷入本仓库的内核。

## 1. 源码和构建环境

| 项目 | 本机情况 |
| --- | --- |
| 机型 | 真我 GT5 Pro（RMX3888 / RE5C37） |
| 平台 | SM8650 |
| 系统 | ColorOS 17 / Android 17，后续验证固件为 RMX3888_17.0.0.120(CN01) |
| 原厂内核 | `6.1.157-android14-11-o-gdb34703cc893` |
| 工具链 | Android Clang / LLD 17.0.2（r487747c） |

使用 Nord 5 的官方源码，分支均为 `oneplus/sm8635_b_16.0.0_nord_5`：

- [内核源码](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635/tree/oneplus/sm8635_b_16.0.0_nord_5)
- [厂商模块及设备树源码](https://github.com/OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_sm8635/tree/oneplus/sm8635_b_16.0.0_nord_5)

虽然 Nord 5 是 SM8635，但这套源码可以作为 GT5 Pro 的构建基线。建议先拿到自己设备的原厂配置（如 /proc/config.gz）、内核版本串、boot、vendor_boot，以及同一固件的 vendor_dlkm、system_dlkm 模块。保留原厂镜像，确保能回退。

构建时注意厂商源码的目录结构和符号链接，特别是 cpu、storage、synchronize、oplus_resctrl 等相关目录。可以参考[已有源码包的构建说明](archive/sources/source-r45/README.md)，但配置应根据目标机型调整，不必开启其中的 Memcomp。

另外，[cctv18 PR #85](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85) 提到了从 Nord 5 厂商源码同步七个 kernel/oplus_cpu/sched/ 相关文件的做法。这是社区提供的构建适配参考，我没有单独验证这一步对 GT5 Pro 是否必不可少。

## 2. 编译成功，但开机黑屏或反复重启

我遇到的是 fastboot boot 后一直黑屏，电脑也识别不到 USB 设备，并不是普通的开机动画卡住。参考 PR #85，主要排查了以下两个问题。

### 2.1 重复导出的 test_task_ux

检查 block/blk-mq.c 中的：

```c
EXPORT_SYMBOL_GPL(test_task_ux);
```

如果内核和 vendor_boot 中的厂商模块（例如 oplus_bsp_task_sched.ko）同时导出这个符号，就可能导致模块加载失败。

PR #85 的一加 12 适配方案包含移除内核侧的冲突导出，但该 PR 还做了其他修改，不能认为只删这一行就一定能开机。GT5 Pro 上实测也是如此：仅处理这个符号后仍然黑屏。其他机型建议先确认是否存在相同冲突。

### 2.2 task_struct 的 KABI 槽位不一致

这次真正起作用的修改是 include/linux/sched.h 中的 task_struct 布局调整。

简单来说，厂商预编译模块会按原厂内核的数据结构布局访问内存。如果自编内核把某个字段放到了不同的位置，即使模块能够加载，也可能在运行时访问错误的数据。

本次使用的 Nord 5 源码配置为 SLIM_SCHED，而 GT5 Pro 原厂配置为 HMBIRD_SCHED。Nord 5 在启用 SLIM_SCHED 时，会把 dmabuf_info 放在 slot 4；从公开源码布局和本机对照结果看，GT5 Pro 原厂模块很可能需要它位于 slot 2。

启用 SLIM_SCHED 时的布局对比：

| 槽位 | Nord 5 原始布局 | 本机适配后的布局 |
| --- | --- | --- |
| 1 | saved_state | saved_state |
| 2 | sched_prop | dmabuf_info |
| 3 | scx | sched_prop |
| 4 | dmabuf_info | scx |

参考 PR #85，本机使用的修改如下：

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

这里只展示相关代码，不是完整补丁。slot 3、4 的用途取决于配置，其他机型也需要核对自己的原厂布局。

### 2.3 当时的对照实验（2026-11-23）

| 测试 | 结果 |
| --- | --- |
| 原厂 boot 直接临时引导 | 正常 |
| 原厂内核用相同脚本重新打包 | 正常 |
| 原厂内核补零至自编 Image 大小再打包 | 正常 |
| 自编内核仅处理 test_task_ux | 黑屏、USB 不枚举 |
| 在上一组基础上再删一个导出符号 | 仍然黑屏 |
| 补上 KABI 槽位调整 | 正常进入系统，boot_completed=1 |

这些结果说明，本次问题更可能出在自编内核本身，而不是打包方式或镜像大小。调整 KABI 槽位后确实恢复了启动，不过当时没有直接捕获到具体是哪个模块、哪条指令导致的硬挂死。

[我的完整排查过程和实测结果（PR #85 评论）](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85#issuecomment-7101371967)

## 3. 能开机，但 Wi-Fi、蓝牙或网络异常

除了符号兼容性，还要注意下面两个容易遗漏的地方。

### 3.1 内核版本串

GT5 Pro 原厂的 /system_dlkm/lib/modules/ 目录包含内核版本串。早期我给自编内核添加了自定义版本后缀，结果部分模块（如 rfkill、tipc）找不到对应目录，网络功能出现异常。

如果继续使用原厂模块和加载方式，建议保留目标设备原厂版本串。本机配置为：

```text
CONFIG_LOCALVERSION="-android14-11-o-gdb34703cc893"
```

最终生成的内核版本应为：

```text
6.1.157-android14-11-o-gdb34703cc893
```

注意构建脚本可能额外添加 Git 后缀，以最终的 kernel release 为准。其他机型应使用自己固件对应的版本，而不是照抄这个值。如果同时调整了模块目录和加载配置，保留原版本串并非唯一办法。

[早期问题记录](https://github.com/ltcdz5/gt5pro-pulse-kernel/blob/e70893c6bce532f0f4b9fb69b81bb8c9c85d2f26/README.md)

### 3.2 原厂模块签名证书

版本串正确也不代表模块一定能加载。原厂 GKI 模块的签名信任关系，以及 GKI 对受保护导出符号的访问限制，都可能影响模块加载，需要结合日志分别排查。

本机适配时将原厂模块对应的公开证书加入内核构建，并通过 CONFIG_SYSTEM_TRUSTED_KEYS 指定证书列表。GT5 Pro 的 .120 固件还涉及另一张 OEM 公钥，因此后续构建同时保留了新旧两张。

可以参考[证书配置及检查脚本说明](archive/sources/source-r45/README.md#证书)。本机使用 cert_gate.sh 检查证书是否进入最终 Image，两张证书对应的列表长度记录为 2714 字节。这只是本机数据，不是其他机型的标准。

这里用的是公开的验证证书，不需要厂商私钥，也不是给 boot 做原厂 AVB 签名。不要把关闭签名检查或强制加载模块当成兼容性修复。

## 4. 检查厂商模块是否兼容

编译通过、能进入桌面，不代表厂商功能都正常。建议把目标固件的三类模块都纳入检查，而不只是 vendor_dlkm。

| 位置 | 主要检查内容 |
| --- | --- |
| vendor_boot | 开机早期加载的模块、重复或缺失的符号、KABI 布局 |
| vendor_dlkm | 厂商调度、存储、内存管理等模块依赖 |
| system_dlkm | 模块目录、签名信任、GKI 符号访问限制 |
| 三类模块均需检查 | 所需导出符号、模块间依赖、符号 CRC |

可以将模块中的未定义符号和 __versions 与新内核的 vmlinux.symvers、其他提供依赖的模块进行比较。重点看新内核是否丢失了原有接口，或者改变了模块所依赖的符号版本。CRC 一致也不能证明结构体布局和运行行为都正确。

例如，[本机 R91 的检查记录](docs/verification/VERIFY-pulse2-r91.md#闸门) 覆盖 vendor_boot 490 个、vendor_dlkm 439 个、system_dlkm 60 个模块。在该检查口径下，可匹配的符号未发现 CRC 失配；原有缺失计数为 28 / 28 / 0，没有新增。相对更早的基线仍有 Zstd 升级引入的 10 个 CRC 变化。

这些数据只是一次模块兼容性检查的结果，不是所有模块均能加载或所有功能均正常的证明。

### 已知限制：部分 HMBIRD 接口缺失

在 PR #85 讨论时，相关公开的 6.1.157 源码没有完整提供 GT5 Pro 原厂 HMBIRD 所需的接口，部分 HMBIRD 和 lru_gen 导出缺失。本机有三个厂商模块未能加载：

- oplus_bsp_sched_ext.ko
- oplus_bsp_game_opt.ko
- oplus_bsp_mm_ermreclaimd.ko

虽然当时能够正常进入系统，但厂商调度、游戏优化及内存管理功能可能受到影响。能开机不等于完整恢复原厂功能。

[PR 作者关于该问题的回复](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85#issuecomment-7102694035)

## 5. 推荐的适配顺序

1. 备份原厂镜像，收集目标固件的配置、版本串、模块和证书。
2. 先编译一个尽量接近原厂的基线，检查符号冲突、KABI 布局及构建问题。
3. 核对三类模块的依赖、CRC、版本串和证书，记录已知缺失项。
4. 如果设备支持临时引导且 Bootloader 已解锁，优先使用 fastboot boot 验证，出现问题时尽量做单变量对照。
5. 开机后检查 dmesg、模块加载、Wi-Fi、蓝牙、移动网络实际流量、相机、存储、充电和休眠。建议先解决基础兼容问题，再逐步加入其他功能。

这些是建议的检查项目，不代表本项目已经全部完成专项验证。短时开机测试和离线检查不能替代长期真机测试。

## 参考与致谢

感谢 RamuSriram、fatalcoder524 及相关贡献者提供的构建适配和 KABI 修复方案。

- [cctv18 PR #85：6.1.157 构建及适配](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85)
- [本人在 GT5 Pro 上的独立复现与验证](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85#issuecomment-7101371967)
- [本仓库的源码构建与证书说明](archive/sources/source-r45/README.md)
- [厂商模块检查记录](docs/verification/VERIFY-pulse2-r91.md)

如果想移植 Memcomp，可以另外参考我的 [6.1 移植说明](https://github.com/ltcdz5/memcomp/blob/port/6.1-sm8650/PORTING-6.1.md) 和[移植补丁](https://github.com/ltcdz5/memcomp/tree/port/6.1-sm8650/patches/6.1)。
