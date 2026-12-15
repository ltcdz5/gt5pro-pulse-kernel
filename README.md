# Pulse Kernel · 真我 GT5 Pro

**Pulse Kernel 是面向真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17）的 Android 内核，配套 Pulse Kernel Addon 附加模块。**
内核基于 Linux 6.1.157，包含 memcomp 内存压缩移植、编译优化、网络、存储稳定性和厂商模块兼容改动。

English: **Pulse Kernel is an Android kernel for Realme GT5 Pro (RMX3888 / SM8650 / ColorOS 17), with a companion KernelSU/APatch addon.**

当前推荐 **Pulse Stable 1215**，配套 **Pulse Kernel Addon v1.9.4**。这是第一个以精简 Memcomp 架构为基础、并对照原厂内核补齐回收/KMI 兼容导出的稳定版本。
[下载 Pulse Stable 1215](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse-stable-1215) ·
[上一版 8 页批量说明](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse2-r95-batch8) ·
[稳定基线 #95](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse2-r95) ·
[Pulse Stable 1215 源码输入](source-pulse-stable-1215/README.md) ·
[memcomp 6.1 移植 fork](https://github.com/ltcdz5/memcomp) ·
[OKI 6.1.157 设备适配经验](OKI-6.1.157-PORTING.md) ·
[Pulse Stable 1215 验证](VERIFY-pulse-stable-1215.md) ·
[历史版本](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases)

> 自编译内核，仅在真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17
> `RMX3888_17.0.0.120(CN01)`）上完成适配与验收。其他设备或系统版本需要自行确认；
> 刷写前备份 `boot`，风险自行承担。

> [!IMPORTANT]
> **开发状态（2026-12-15）**
>
> Pulse Stable 1215 作为新的稳定基线：默认逐页同步，8 页同步批量可手动切换；软件异步回收已移除；原厂回收/KMI 布局与兼容导出已补齐。构建、QEMU 全场景回读和模块门禁均通过，理论上可稳定日用。

## 内核特性

- **内核基础**：Linux 6.1.157，目标平台 SM8650 / RMX3888；内核版本串保持 `6.1.157-android14-11-o-gdb34703cc893`，保证 `/system_dlkm` 厂商模块查找一致。
- **编译路线**：Clang 17.0.2、ThinLTO、AutoFDO 双构建、CFI、SCS、PGO/BOLT；两版只改变 `CONFIG_AUTOFDO_CLANG`。
- **内存**：memcomp 默认 Zstd 逐页同步，8 页同步批量可手动切换，MGLRU 开启，zram / zswap 关闭。
- **压缩**：LZ4 1.10.0（含 ARM64 ASM 解压）和 Zstd 1.6.0。
- **网络**：BBRv3（默认 `cubic`）、TCP Brutal、BetterNet netfilter。
- **存储与稳定性**：F2FS、UFS、SSG、alarmtimer、PCIe PME、TCP `kfree_rcu` 等修复。
- **厂商兼容**：6.1 kABI 使用独立 transport 表，不修改 `swap_info_struct`，厂商模块 CRC 保持一致；内嵌两张 OEM 公钥。
- **附加模块**：Pulse Kernel Addon 独立提供 ColorOS 内存策略屏蔽、主动回收控制、WebUI 和元模块挂载适配；内核和模块可以分别更新。

## 当前亮点

- **首个稳定基线**：Pulse Stable 1215 以精简 Memcomp 执行架构为基础，默认逐页同步；8 页同步批量可手动切换。
- **执行路径重构**：8 页同步批量先连续 unmap，再统一压缩和存储，不依赖后台异步 worker。
- **软件异步删除**：workqueue 异步池、异步请求、异步 KUnit 和不可达硬件 acomp 池已移除；`exec_mode=async` 不再可用。
- **架构简化**：同步 batch 只保留必要的共享 reclaim context，`memcomp_deferred` 缩减至 208 B；异步 fill/busy 状态不再占用扫描栈。
- **原厂 KMI 对齐**：`scan_control` 恢复原厂 128 B 布局，`android_vendor_data1` 回到偏移 120；补齐 9 个 MGLRU/回收 hook、`isolate_folio` 和 `ufshcd_dealloc_host` 兼容导出。
- **统一集成**：保留 #92 的 zsmalloc 直接写入；#93 两项 kmap 迁移经独立验证没有稳定收益，不采用。
- **双构建**：ThinLTO 与 ThinLTO + AutoFDO 使用同一功能源码、配置和运行策略，仅保留编译优化差异；非 LTO 只作内部测试基线。
- **Addon 通用元模块适配**：Addon 1.9.3 起在模块树内生成 `my_stock` 配置，由 NoMount、Hybrid Mount 等支持该分区的元模块统一挂载，不再依赖单一元模块专用命令。
- **验收**：AutoFDO 版通过逐页、8 页批量、尾批、32 页批量和双向切换 QEMU 回读；ThinLTO 版通过逐页/8 页批量冒烟；490 项模块静态依赖与 CRC 门禁通过。详细证据见 [Pulse Stable 1215 验证](VERIFY-pulse-stable-1215.md)。
- **稳定性**：按当前构建、KMI、模块和功能门禁，本版理论上可稳定日用，并作为后续精简架构版本的基线。

详细改动见 [Pulse Stable 1215 说明](RELEASE-pulse-stable-1215.md)；上一版批量机制见 [8 页批量说明](RELEASE-pulse2-r95-batch8.md)，历史稳定基线见 [#95 说明](RELEASE-pulse2-r95.md)。

## 架构与 6.1 深度适配

<img src="assets/memcomp-reclaim-architecture-pulse-stable-1215.svg" alt="Pulse Kernel memcomp 内存回收执行架构" width="100%">

这张图对应 Pulse Stable 1215。控制层保留内核主动回收控制器，执行层默认逐页同步，
可选 8 页同步批量；软件异步已删除。Addon 1.9.4 负责初始化、启停、
参数恢复、监控和 `my_stock` 厂商配置生成，并由支持该分区的元模块挂载。
外层虚线框表示操作系统内存管理范围，内核回收是其中一部分。

内核主动回收控制器根据压力事件、水位、PSI/CPU 闸门与预算选择冷后台 memcg。
逐页同步是默认路径；切换到批量后，一次扫描先 unmap 最多 8 页，再统一压缩和
zsmalloc 存储，请求返回时，本批压缩数据已完成内存存储。direct reclaim 仍保持同步。
软件异步执行路径已移除；`exec_mode=async` 不再可用。

为了在 6.1 上保持完整语义和可用性能，Pulse 在这些路径上做了针对性适配：

- 同步批量只复用一个 reclaim context，不创建后台 worker，也不维护异步池。
- 批量深度由 `memcomp.sync_batch_pages` 控制；本版发布的 boot 使用 8 页，后续构建可调整。
- direct reclaim / `MADV_PAGEOUT` 保持逐页同步，避免延长直接回收路径的处理延迟。
- 软件异步路径已删除；逐页和批量都不依赖后台 worker 或异步池。
- 缺页等待使用 `folio_put_wait_locked()`，不再多持引用阻塞回收。
- 6.1 kABI 适配使用独立 transport 表，不改 `swap_info_struct`，厂商模块 CRC 不变。

## 与上游 memcomp 的区别

上游是 [nakixii/memcomp](https://github.com/nakixii/memcomp)，目标是 Linux 6.11 / 6.12。
本移植的 6.1 补丁序列、适配说明和测试记录单独维护在
[ltcdz5/memcomp](https://github.com/ltcdz5/memcomp) 的 `port/6.1-sm8650` 分支。

| 项目 | 上游 | 本移植 |
|---|---|---|
| 内核版本 | 6.11 / 6.12 | 6.1.157（OnePlusOSS SM8635 Nord 5 基线） |
| 执行后端 | `crypto_acomp`，压缩器可提供同步和异步实现 | 6.1 精简同步路径；软件 workqueue 异步和不可达 acomp 池已移除 |
| 执行模式 | 同步路径，以及异步压缩器可用时的前台批量异步 | 默认逐页同步；可选 8 页同步批量；无软件异步模式 |
| 批量方式 | 前台异步 batch 最多 32 页 | 同步 batch 使用 8 页，一次 unmap 后统一压缩和存储 |
| worker | 由 `crypto_acomp` 驱动，不使用软件 workqueue worker | 无软件 worker |
| kABI | `swap_info_struct` 新字段 | 独立 transport 表，不改结构体，厂商 CRC 不变 |
| Zstd | 内核自带 1.5.x | 1.6.0，默认负档 |

完整差异和补丁见 [`source-pulse-stable-1215/README.md`](source-pulse-stable-1215/README.md)；上一版批量源码见 [`source-r95-batch8/README.md`](source-r95-batch8/README.md)；历史基线源码见 [`source-r95/README.md`](source-r95/README.md)。

## 安装

### AK3（推荐）

推荐安装 `Pulse2-AK3-RMX3888-17.0.0.120-pulse-stable-1215-afdo.zip`（AutoFDO）或 `Pulse2-AK3-RMX3888-17.0.0.120-pulse-stable-1215-thinlto.zip`（ThinLTO 对照）。两者只差编译优化；boot cmdline 均固定 `memcomp.sync_batch_pages=8`。历史稳定基线仍可下载 `#95` 的 AK3。

- 支持当前 `_a` 或 `_b` 槽；OTA 待切槽、快照合并或目标槽不明确时安装器会退出；
- 只写目标槽（`boot_a` 或 `boot_b`），写完回读校验；
- 要求 Oplus 平台、Android 17，且目标 `boot` 内嵌内核不低于 Linux `6.1.157`；
- 当前 `boot` 的 SHA-256 只作提示，不再因原厂或历史版本白名单不匹配而拒绝；包内镜像仍做强校验；
- 支持 Kernel Flasher 和 Recovery 脚本安装；重复安装同一镜像会直接退出。

<details>
<summary>手动 dd</summary>

```sh
slot=$(adb shell getprop ro.boot.slot_suffix | tr -d '\r')
test -n "$slot" || exit 1
adb push boot-pulse2-afdo-pulse-stable-1215-full.img /data/local/tmp/ || exit 1
adb shell "su -c 'dd if=/data/local/tmp/boot-pulse2-afdo-pulse-stable-1215-full.img of=/dev/block/by-name/boot${slot} bs=4M conv=fsync'" || exit 1
adb shell "su -c 'sha256sum /dev/block/by-name/boot${slot}'"
```

回读 SHA-256 应为
`8d918edb61609c53636ec2253b706438be82e9950e80176a85385ed17ae4c512`。
手动写入前先备份当前 boot。fastboot 写入只应针对当前活动槽，避免误写另一槽。

</details>

### 附加模块

启用支持 ColorOS `my_stock` 的元模块后刷 `Pulse-Kernel-Addon-v1.9.4.zip`。它合并内存管理屏蔽和主动回收：

- 覆盖 OSense / Nirvana 两份内存配置，保留厂商交换、相机丢页缓存和后台排名；
- 通过 cgroup v2 `memory.reclaim` 小批量回收冷后台工作集；默认逐页同步，可手动切到 8 页同步批量；
- Scene 已适配 Memcomp 数据显示；
- 单页 WebUI 显示内存、Memcomp、屏蔽状态、主动回收状态、PSI 趋势、回收统计和日志复制；
- 从 1.9.3 起在模块树内生成 `my_stock` 配置，由元模块统一挂载，不再调用单一元模块专用命令；
- 安装时停用旧的 `pulse_bg_retention` 和 `pulse_active_reclaim`，保留回退目录。

附加模块除数据显示外，还提供主动回收控制，并屏蔽部分 ColorOS 内存管理策略。

**元模块兼容性：** NoMount、Hybrid Mount 6.2.6 默认 OverlayFS 已完成真机验证；NoMount-Suite、ZeroMount 依据上游源码默认处理 `my_stock`；Magic Mount-rs 的 `Tools-cx-app` 版本需要配置 `extra_mount=my_stock`。同名 XML 可能与其他模块冲突。

源码与说明见 [`addon-v1.9.4/README.md`](addon-v1.9.4/README.md)，
验证记录见 [`VERIFY-addon-v1.9.4.md`](VERIFY-addon-v1.9.4.md)。
模块 ZIP SHA-256：`4e6d936f7253b01843fa7c0bac8e382c652b37f3f012a2876bfebdb4818838fd`。

主动回收是可选功能；对应内核路径已完成构建、KMI、模块和 QEMU 功能门禁。

## 已知问题

- 自编译内核，刷写前务必备份原厂 boot。
- `mincore()` 会把压缩条目报告为驻留，判断回收要看 RSS 和 memcomp 统计。
- 关闭 zram 后，依赖内核 zram API 的厂商模块不会加载。
- 部分厂商私有扩展模块不属于本稳定版的依赖基线，不要把它们作为日常稳定性前提。
- 8 页批量降低了后台回收线程 CPU 成本；PSI、慢读率、长期帧时间、功耗和保活适合在日常使用中持续观察。
- 软件异步回收已删除，不提供 async 执行模式。
- 多个模块提供同名 `my_stock/etc/extension/*.xml` 时可能发生共存冲突；需要固定来源时，禁用或在元模块中排除另一个同路径模块。
- AutoFDO profile 沿用既有采样，属于近似匹配；QEMU 和启动验收只作为功能与稳定性依据，不作为量化性能承诺。

## 版本历史

| 版本 | 关键变化 |
|---|---|
| `Pulse Stable 1215` | 首个精简架构稳定基线；原厂 `scan_control` 128 B 与回收/KMI 兼容导出补齐；逐页/8 页同步批量；AFDO/ThinLTO 双构建；Addon 1.9.4 |
| `#95 r2b-noacomp` | 删除软件异步执行和 acomp 直接依赖；逐页/8 页同步批量；208 B deferred 结构；AFDO/非 AFDO 双构建；Addon 1.9.4 适配 async 不可用 |
| `#95 batch8` | 8 页同步批量实验；默认逐页同步；软件异步降为已基本放弃的兼容路径；Addon 1.9.3 通用元模块适配 |
| `#95` | 统一 #92 直写；ThinLTO 与 ThinLTO + AutoFDO 双构建；#93 kmap 不采用 |
| `#91` | `memory.reclaim` 复用 Memcomp 异步执行；持久双缓冲、目标收割；Addon v1.7.0 联动 |
| `#90` | 持久批次、提前归还、部分收割、紧急异步、缺页引用修复 |
| `#70b` / `#70` | codec 持久化 boot cmdline；Zstd 工作区约 −54% |
| `#69` | 紧急 kswapd 改同步；高压回读 P99 降低 12–30% |
| `#68` / `#66` | memcg / record cache 优化；Zstd `-1`，worker 绑定扫描 CPU |
| `#52` / `#51` / `#47` | Zstd 1.6.0；算法重启生效；尾批同步 |
| `#45` 及更早 | 移植修复与全量审计 |

完整记录见 [Releases](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases) 和各版本 `RELEASE-*.md`。

## 来源与许可

- 内核基线：[OnePlusOSS SM8635](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635)（GPL-2.0）
- memcomp 上游：[nakixii/memcomp](https://github.com/nakixii/memcomp)（GPL-2.0）
- 补丁参考：[cctv18/oppo_oplus_realme_sm8650](https://github.com/cctv18/oppo_oplus_realme_sm8650) 及 [PR #85](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85) 的设备适配经验。
- zsmalloc 直接写入来源：[Sergey Senozhatsky 的 PATCH v9 14/19 "zsmalloc: introduce new object mapping API"](https://lists.openwall.net/linux-kernel/2025/02/27/414)（2025-02-27）。
- 厂商内存管理策略屏蔽参考：[嘟嘟斯基（helloklf）](https://github.com/helloklf) 的 Scene Swap Controller。
- Memcomp 监控与 PAGEOUT/COLD 参考：[ferstar/kernel_manifest](https://github.com/ferstar/kernel_manifest)（GPL-2.0）。
- 6.1.157 适配参考：[RamuSriram](https://github.com/RamuSriram)、[fatalcoder524](https://github.com/fatalcoder524) 的构建适配及 KABI 兼容性修复方案（[cctv18 PR #85](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85)）。
- AK3 模板：[osm0sis/AnyKernel3](https://github.com/osm0sis/AnyKernel3)

原创内核补丁、脚本、模块与文档按 **GPL-2.0-only** 提供，见 [LICENSE](LICENSE) 和 [NOTICE](NOTICE)。
内核补丁保留所修改文件的原始许可证；字体 Inter、Source Han Sans SC、Noto Sans SC 使用
**SIL OFL-1.1**，见 `addon-v1.9.4/webroot/OFL-*.txt`。
