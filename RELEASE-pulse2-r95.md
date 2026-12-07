# Pulse2 #95 · 双构建测试版

适用于 **真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17 `RMX3888_17.0.0.120(CN01)`）**。

这是一个测试版本（Pre-release），不是稳定版。刷写前请先备份当前 `boot`，并确认手机已经解锁 Bootloader、具备可用的 Recovery 或 Kernel Flasher。

## 两个版本有什么区别？

本次提供两套功能完全相同、只有编译方式不同的内核：

| 版本 | 编译方式 | 适合谁 |
|---|---|---|
| **AutoFDO 版** | ThinLTO + AutoFDO | **推荐，第一次刷或直接在手机上使用。** 已在真机 `boot_a` 启动通过 |
| **ThinLTO 版** | ThinLTO | 想使用更保守的编译路线，或需要排查编译相关问题 |

两版使用同一份功能源码、配置和运行策略，只有编译优化不同。**本版本不宣称额外的真机性能提升**；AutoFDO 的采样 profile 来自 #93 真机，但采样树包含本版已撤回的 kmap，属于近似匹配，不是严格同源码 profile。

## 我该下载哪个文件？

先看清楚“刷写文件”和“模块/源码文件”的区别：

| 文件 | 是什么 | 怎么用 |
|---|---|---|
| `Pulse2-AK3-RMX3888-17.0.0.120-95-afdo.zip` | **AutoFDO 内核刷机包（推荐）** | 在 Kernel Flasher、Recovery 或支持 AnyKernel3 的 root 工具中刷入；只写当前槽的 `boot`，写入后回读校验 |
| `Pulse2-AK3-RMX3888-17.0.0.120-95-thinlto.zip` | **ThinLTO 内核刷机包** | 同上，仅编译方式不同 |
| `boot-pulse2-r95-afdo-full.img` | AutoFDO 完整 `boot` 镜像（192 MiB） | 不用 AK3、准备手动 `dd` 或 Recovery 刷写时使用 |
| `boot-pulse2-r95-thinlto-full.img` | ThinLTO 完整 `boot` 镜像（192 MiB） | 同上 |
| `boot-pulse2-r95-afdo-small.img` / `boot-pulse2-r95-thinlto-small.img` | 精简 `boot` 镜像（约 37 MiB） | 仅给有分区大小限制的工具使用；普通用户不用 |
| `Pulse-Kernel-Addon-v1.7.0.zip` | **附加模块，不是内核** | 在 KernelSU / APatch 等模块管理器中安装；不改内核分区，可单独停用和卸载 |
| `pulse2-r95-source.tar.gz` | **源码包，不能刷机** | 给开发者和构建者使用，包含源码、两种配置、符号表、profile、构建脚本和说明 |
| `sha256sums-r95.txt` | 校验清单 | 下载全部文件后核对 SHA-256 |
| `Image.r95-*`、`config.pulse2-r95-*`、`vmlinux.symvers-r95-*` | 开发/审计文件，不能刷机 | 用于核对构建、配置和导出符号 |

如果只想在手机上用，**下载 `Pulse2-AK3-RMX3888-17.0.0.120-95-afdo.zip` 就够了**；需要附加模块时再下载 `Pulse-Kernel-Addon-v1.7.0.zip`。

## 怎么刷入？

### 方法 A：AK3 刷机包（推荐）

1. 先备份当前槽的 `boot`，确认电量充足、数据线稳定。
2. 下载对应的 AK3 ZIP（默认选 `-95-afdo.zip`）。
3. 在 Kernel Flasher、Recovery 或支持 AnyKernel3 的 root 工具中选择这个 ZIP 刷入。安装器只会写当前槽的 `boot_a` 或 `boot_b`；OTA 待切槽、快照合并或目标槽不明确时会退出。
4. 重启手机，等待系统完整启动。
5. 需要附加模块时，再在 KernelSU / APatch 中安装 `Pulse-Kernel-Addon-v1.7.0.zip`。

### 方法 B：手动写入 `boot` 分区

只建议熟悉 ADB 和 `dd` 的用户使用。以 AutoFDO 完整镜像为例：

```sh
slot=$(adb shell getprop ro.boot.slot_suffix | tr -d '\r')
test -n "$slot" || exit 1
adb push boot-pulse2-r95-afdo-full.img /data/local/tmp/ || exit 1
adb shell "su -c 'dd if=/data/local/tmp/boot-pulse2-r95-afdo-full.img of=/dev/block/by-name/boot${slot} bs=4M conv=fsync'" || exit 1
adb shell "su -c 'sha256sum /dev/block/by-name/boot${slot}'"
```

回读 SHA-256 应为：

`ef6b237ce84e7c106368a4cbdf64879d295fb01a278d8501640c0397691c9ab0`

**只写 `boot_a` 或 `boot_b`，不要碰 `init_boot`、`vendor_boot`、`super`、`userdata`。** 本机 bootloader 拒绝 `fastboot flash boot_*`，请使用 AK3 或 `dd`。

## 刷完怎么确认？

重启后执行：

```sh
adb shell getprop sys.boot_completed
adb shell getprop ro.boot.slot_suffix
adb shell uname -v
adb shell uname -r
```

期望看到：

- `sys.boot_completed` 为 `1`
- `uname -v` 包含 `#95`
- `uname -r` 为 `6.1.157-android14-11-o-gdb34703cc893`

再检查 Wi-Fi、移动数据、蓝牙、相机和 Memcomp 状态。若无法启动，用刷机前备份的原 `boot` 回退。

## 附加模块是什么？

`Pulse-Kernel-Addon-v1.7.0.zip` 是 **KernelSU / APatch 模块**，不是内核镜像，不能当作 `boot.img` 刷入。

它提供：

- 内存管理屏蔽：覆盖 OSense / Nirvana 两份内存配置，保留厂商交换、相机丢页缓存和后台排名；
- 主动回收：通过 cgroup v2 `memory.reclaim` 小批量回收冷后台工作集；内核支持时自动复用 Memcomp 异步批次，旧内核或停用时回到同步；
- Scene 数据显示：Scene 已适配 Memcomp 数据；
- 单页 WebUI：显示内存、Memcomp、屏蔽状态、主动回收状态、预算和回收统计。

附加模块不修改内核分区，可以单独停用、卸载和回退。当前仅在 NoMount 元模块下测试通过；其他元模块需要自行验证。

## 源码包是什么？

`pulse2-r95-source.tar.gz` 是给开发者和构建者使用的 **源码归档，不是刷机包**。里面包含：

- 完整内核源码；
- AutoFDO / ThinLTO 两套构建配置；
- `vmlinux.symvers` 导出符号表；
- AutoFDO profile、采样说明和权重；
- 构建脚本、补丁来源和复现说明。

只想刷机的用户不需要下载它。

## 这次更新了什么？

- 以 #91 已验证的 Memcomp、异步回收和主动回收为功能基线；
- 保留 #92 的 zsmalloc `zs_obj_write()` 直接写入；
- #93 的两项 kmap 迁移经独立验证没有稳定收益，本版不采用；
- 首次统一提供 ThinLTO 与 ThinLTO + AutoFDO 两种构建；
- 两版功能配置相同，仅编译优化不同，非 LTO 仅保留为内部测试基线。

## 验证情况

- 两版均通过构建、kABI 和导出符号检查：15,610 个导出符号排序后与 #91 一致；
- 厂商模块 CRC：vbm 490、vendor_dlkm 439、system_dlkm 60，mismatch 0；既有缺失 28 / 28 / 0；
- 双 OEM 公钥证书闸门通过；
- 两版均通过 ARM64 QEMU TCG 离线启动和 207,872 页数据校验，异步压缩实际触发，无数据 mismatch、OOM、panic 或真实 swap；
- AutoFDO 版已只写手机 `boot_a` 刷入并启动到 `#95`：`sys.boot_completed=1`、Zstd、异步和主动回收开启、628 个模块，未观察到 panic / Oops / CFI failure；
- ThinLTO 版只做了 QEMU 验证，未在真机刷入。

详细记录见 `VERIFY-pulse2-r95.md`。

## 已知限制

- 测试版，仅在真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17 `.120`）上适配和测试通过；其他机型或系统版本需要自行测试。
- 不包含长期稳定性、应用保活、功耗、深睡和帧时间专项结论；QEMU 数据不能等同于真机性能。
- AutoFDO profile 来自 #93 真机采样，采样树包含本版已撤回的 #93 kmap，属于近似匹配，未重新采样。
- `boot` 的 AVB 元数据继承自底包，不代表原厂签名验证通过。
- 刷机有风险，请先备份原 `boot`，并自行承担风险。

## 校验

下载 `sha256sums-r95.txt` 后核对：

```sh
sha256sum -c sha256sums-r95.txt
```

常用文件 SHA-256：

- `Pulse2-AK3-RMX3888-17.0.0.120-95-afdo.zip`：`4ac4207a5a7689bfaadea1c9d7da4790550d4fcf37433acd677441b99863c944`
- `boot-pulse2-r95-afdo-full.img`：`ef6b237ce84e7c106368a4cbdf64879d295fb01a278d8501640c0397691c9ab0`
- `Pulse-Kernel-Addon-v1.7.0.zip`：`fbe62a40b4e33a43a5bb9e53cd29d2a71cc8547d2d9e5bce9febeb0ccf154028`

## 致谢

- [nakixii/memcomp](https://github.com/nakixii/memcomp)：Memcomp 上游项目；
- [OnePlusOSS](https://github.com/OnePlusOSS)：SM8635 / SM8650 内核基线；
- [ferstar](https://github.com/ferstar/kernel_manifest)：kernel_manifest 项目提供 PAGEOUT/COLD 修复与 Memcomp 监控数据项参考；
- [cctv18](https://github.com/cctv18/oppo_oplus_realme_sm8650)、[RamuSriram](https://github.com/RamuSriram)、[fatalcoder524](https://github.com/fatalcoder524)：6.1.157 适配与 KABI 修复参考；
- [osm0sis/AnyKernel3](https://github.com/osm0sis/AnyKernel3)：AK3 模板。
