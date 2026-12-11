# Pulse Kernel · 真我 GT5 Pro

真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17）的测试内核与配套模块，核心是
**memcomp 内存压缩的 Linux 6.1.157 移植**。

English: **memcomp 6.1 kernel port for Realme GT5 Pro (RMX3888 / SM8650 / ColorOS 17).**

当前发布 **Pulse2 #95**，配套 **Pulse Kernel Addon v1.7.0**。
[下载与验证](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse2-r95) ·
[推荐尝试：8 页批量同步实验版](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse2-r95-batch8) ·
[源码与补丁](source-r95/README.md) ·
[memcomp 6.1 移植 fork](https://github.com/ltcdz5/memcomp) ·
[OKI 6.1.157 设备适配经验](OKI-6.1.157-PORTING.md) ·
[完整验证记录](VERIFY-pulse2-r95.md) ·
[历史版本](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases)

> 测试内核，仅在真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17
> `RMX3888_17.0.0.120(CN01)`）上适配和测试通过。其他设备或系统版本需要自行测试；
> 刷写前备份 `boot`，风险自行承担。

> [!IMPORTANT]
> **开发状态（2026-12-12）**
>
> 现有软件异步压缩路径已准备放弃，仅保留兼容和实验入口，默认关闭，不建议开启。默认执行模式是逐页同步；新增的 8 页同步批量路径推荐尝试，主要用于降低后台回收 CPU 成本，不会强制改变默认设置。

## #95 亮点

- **统一集成**：以 #91 已验证的 Memcomp、异步回收和主动回收为功能基线，保留 #92 的 zsmalloc 直接写入；#93 两项 kmap 迁移经独立验证没有稳定收益，本版不采用。
- **双构建**：ThinLTO 与 ThinLTO + AutoFDO 使用同一功能源码、配置和运行策略，仅保留编译优化差异；非 LTO 只作内部测试基线。
- **主动回收复用异步执行**：`memory.reclaim` 可在 `async_proactive=1` 时复用持久 fill/busy 双缓冲；目标收割限制回收预算，停用后立即回到同步路径。
- **Addon 联动**：Pulse Kernel Addon v1.7.0 保留主动回收策略，`memory.reclaim` 自动受益；Scene 继续显示 Memcomp 数据。
- **验收**：两版均通过 kABI/厂商 CRC/双 OEM 公钥和离线启动数据校验；AutoFDO 已写入真机 `boot_a` 并启动。详细证据见 [#95 验证](VERIFY-pulse2-r95.md)。
- **边界**：AutoFDO profile 来自 #93 真机采样，包含已撤回的 kmap，属于近似匹配；本版本不宣称新增真机性能收益。

详细改动见 [#95 说明](RELEASE-pulse2-r95.md)。

## 架构与 6.1 深度适配

<img src="assets/memcomp-reclaim-architecture.svg" alt="Pulse Kernel memcomp 内存回收执行架构" width="100%">

这张图以 #95 的压缩执行架构为基础，并补充 [R6 原生主动回收实验版](RELEASE-pulse2-r95-proactive-r6.md) 的控制层。
R6 内核控制器根据压力事件、水位、PSI/CPU 闸门与预算选择冷后台 memcg，保留 5 秒兜底轮询；
Addon v1.8.1 仍负责开机初始化、启停、参数恢复和监控，并与内核协调互斥控制权。
推荐基线 #95 + Addon v1.7.0 仍由用户态 daemon 选择 cgroup，经 `memory.reclaim` 发起主动回收。

两种控制方式均复用既有回收执行路径：kswapd 与主动回收在允许时进入共享 fill/busy
持久批次和 Zstd worker；direct reclaim 保持同步，异步池耗尽或失败时回退同步存储。
目标收割、预算约束及压缩结果验收保持原有语义。R6 尚未脱离 Addon 的开机初始化，也不替代 #95 推荐基线。

为了在 6.1 上保持完整语义和可用性能，Pulse 在这些路径上做了针对性适配：

- 持久批次跨 `shrink_folio_list()` 保留，减少批次空转和重复提交。
- 提交前提前归还 + 部分收割，缩短 folio 持有时间，避免回收方等整批结束。
- `kswapd` 可异步，direct reclaim / `MADV_PAGEOUT` 保持同步；软件 worker 绑定发起压缩的 CPU。
- 缺页等待使用 `folio_put_wait_locked()`，不再多持引用阻塞回收。
- 6.1 kABI 适配使用独立 transport 表，不改 `swap_info_struct`，厂商模块 CRC 不变。

## 与上游 memcomp 的区别

上游是 [nakixii/memcomp](https://github.com/nakixii/memcomp)，目标是 Linux 6.11 / 6.12。
本移植的 6.1 补丁序列、适配说明和测试记录单独维护在
[ltcdz5/memcomp](https://github.com/ltcdz5/memcomp) 的 `port/6.1-sm8650` 分支。

| 项目 | 上游 | 本移植 |
|---|---|---|
| 内核版本 | 6.11 / 6.12 | 6.1.157（OnePlusOSS SM8635 Nord 5 基线） |
| 异步后端 | `crypto_acomp` | `acomp`，无 Zstd acomp 时回退到 workqueue 软件池 |
| 异步来源 | 不区分回收来源 | kswapd 与 `memory.reclaim`（`async_proactive=1`）可异步；direct reclaim / `MADV_PAGEOUT` 同步 |
| 尾批 | 统一提交 | 无重叠机会的尾批直接同步存储 |
| worker | 无软件 worker | 绑定发起压缩的 CPU |
| kABI | `swap_info_struct` 新字段 | 独立 transport 表，不改结构体，厂商 CRC 不变 |
| Zstd | 内核自带 1.5.x | 1.6.0，默认负档 |

完整差异和补丁见 [`source-r95/README.md`](source-r95/README.md)。

## 功能概览

- **内存**：memcomp 默认 Zstd 混合异步；MGLRU 开启；zram / zswap 关闭；主动回收异步由 Addon 控制。
- **压缩**：LZ4 1.10.0（含 ARM64 ASM 解压）、Zstd 1.6.0。
- **网络**：BBRv3（默认 `cubic`）、TCP Brutal、BetterNet netfilter。
- **稳定性**：F2FS / UFS / SSG / alarmtimer / PCIe PME / TCP `kfree_rcu` 等修复。
- **设备兼容**：仅适配并测试通过真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17 `.120`）；
  其他设备或系统版本需要自测。内核版本串保持 `6.1.157-android14-11-o-gdb34703cc893`，内嵌两张 OEM 公钥。

## 安装

### AK3（推荐）

在支持 AnyKernel3 的工具中选择 `Pulse2-AK3-RMX3888-17.0.0.120-95-afdo.zip`（手机优先试用）或 `Pulse2-AK3-RMX3888-17.0.0.120-95-thinlto.zip`（保守 ThinLTO）。两者只差编译优化。

- 支持当前 `_a` 或 `_b` 槽；OTA 待切槽、快照合并或目标槽不明确时安装器会退出；
- 只写目标槽（`boot_a` 或 `boot_b`），写完回读校验；
- 要求 Oplus 平台、Android 17，且目标 `boot` 内嵌内核不低于 Linux `6.1.157`；
- 当前 `boot` 的 SHA-256 只作提示，不再因原厂或历史版本白名单不匹配而拒绝；包内镜像仍做强校验；
- 支持 Kernel Flasher 和 Recovery（Recovery 仅脚本级验证，尚未实机刷写）；重复安装 #95 会直接退出。

<details>
<summary>手动 dd</summary>

```sh
slot=$(adb shell getprop ro.boot.slot_suffix | tr -d '\r')
test -n "$slot" || exit 1
adb push boot-pulse2-r95-afdo-full.img /data/local/tmp/ || exit 1
adb shell "su -c 'dd if=/data/local/tmp/boot-pulse2-r95-afdo-full.img of=/dev/block/by-name/boot${slot} bs=4M conv=fsync'" || exit 1
adb shell "su -c 'sha256sum /dev/block/by-name/boot${slot}'"
```

回读 SHA-256 应为
`ef6b237ce84e7c106368a4cbdf64879d295fb01a278d8501640c0397691c9ab0`。
手动写入前先备份当前 boot。本机 bootloader 拒绝 `fastboot flash boot_*`。

</details>

### 附加模块

启用元模块后刷 `Pulse-Kernel-Addon-v1.7.0.zip`。它合并内存管理屏蔽和主动回收：

- 覆盖 OSense / Nirvana 两份内存配置，保留厂商交换、相机丢页缓存和后台排名；
- 通过 cgroup v2 `memory.reclaim` 小批量回收冷后台工作集；内核支持时自动复用 Memcomp 异步批次，停用或旧内核自动回到同步；
- Scene 已适配 Memcomp 数据显示；
- 单页 WebUI 除内存、Memcomp 和屏蔽状态外，还显示主动回收状态、预算和回收统计；
- 安装时停用旧的 `pulse_bg_retention` 和 `pulse_active_reclaim`，保留回退目录。

附加模块除数据显示外，还提供主动回收控制，并屏蔽部分 ColorOS 内存管理策略。

**元模块兼容性：** 当前仅在 NoMount 下测试通过；其他元模块需要自行验证。

源码与说明见 [`addon-v1.7.0/README.md`](addon-v1.7.0/README.md)，
验证记录见 [`VERIFY-addon-v1.7.0.md`](VERIFY-addon-v1.7.0.md)。
模块 ZIP SHA-256：`fbe62a40b4e33a43a5bb9e53cd29d2a71cc8547d2d9e5bce9febeb0ccf154028`。

主动回收是实验功能，尚未完成长期稳定性、保活、功耗和帧时间专项。

## 已知问题

- 测试版，刷写前务必备份原厂 boot。
- `mincore()` 会把压缩条目报告为驻留，判断回收要看 RSS 和 memcomp 统计。
- 关闭 zram 后，依赖内核 zram API 的厂商模块不会加载。
- 三个 OPPO 私有模块因公开源码缺少导出无法加载：
  `oplus_bsp_sched_ext`、`oplus_bsp_game_opt`、`oplus_bsp_mm_ermreclaimd`。
- 软件异步与同步压缩的 CPU 预算独立，极端负载下可能叠加。
- `memory.reclaim` 异步批次共享全局异步池；并发很高时可能出现 `pool_empty`，此时自动回退同步，不保证所有请求都走异步。
- `async_proactive` 是运行时状态，重启后由 Addon 根据主动回收配置恢复，不能替代 Addon 的持久化配置。
- AutoFDO profile 采样树包含已撤回的 #93 kmap，且未重新采样；两版都不把 QEMU 或启动验收描述为长期真机性能收益。

## 版本历史

| 版本 | 关键变化 |
|---|---|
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
**SIL OFL-1.1**，见 `addon-v1.7.0/webroot/OFL-*.txt`。
