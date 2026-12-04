# Pulse 内核 · 真我 GT5 Pro

真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17）的自编测试内核与配套模块，核心是 **memcomp 内存压缩的 Linux 6.1.157 移植**。

English: **memcomp 6.1 kernel port (Linux 6.1.157) with in-RAM memory compression for Realme GT5 Pro (RMX3888 / SM8650 / ColorOS 17).**

当前发布 **Pulse2 · build `#90` 日用候选**，配套 **Pulse 内核附加模块 v1.6.0**。
[下载预发布与验证附件](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse2-r90) · [对应源码与构建](source-r90/README.md)

---

## 免责声明

- 仅用于学习交流与个人测试开发，不是稳定版。
- 刷写与重启验收范围仅限真我 GT5 Pro（RMX3888）ColorOS 17 `RMX3888_17.0.0.120(CN01)`。
- 刷内核会修改系统分区，存在变砖、丢数据、失去保修的风险，请先备份 `boot`。
- 作者不对使用本仓库内容造成的任何直接或间接损失负责。

---

## #90 改了什么

#90 是 `#79` 研究线的日用候选，相对手机此前的 `#73` 累计带入四项回收侧改动和一处缺页路径修复：

- 持久批次：把跨 `shrink_folio_list()` 调用的待压出页攒成整批，减少批次数和空转。
- 提前归还：已提交的页在压缩完成后立即交还，不再等整批收尾。
- 部分收割：worker 压完一页就允许回收方取走，缩短 folio 持有时间。
- 紧急异步：`kswapd` 处于紧急优先级时也允许走软件异步，`memcomp.async_urgent=1`。
- 缺页等待修复：`mc16_load_resident()` 在等待 folio 锁时原本多持一个引用，导致回收方 `memcomp_release_folio_reclaim()` 看到 `refs=2` 而失败重试。改用 6.1 的 `folio_put_wait_locked()` 先放引用再等待后，定向 trace 中 `finalize` 由 `ok=0` 变为 `ok=1`。

生产代码只动 `mm/vmscan.c`、`mm/memcomp.c`、`include/linux/memcomp.h`、
`mm/memcomp/{storage,resident}.h`、`mm/internal.h`、`mm/filemap.c`；
`.config` 与 `vmlinux.symvers` 和 `#73` 逐字节一致，没有新增或删除导出符号。
累计差异见 `source-r90/patches/pulse2-r90-vs-r73.patch`。

真机默认按 Zstd 混合异步启动：`memcomp.compressor=zstd`、`async_urgent=1`，
kswapd 走软件异步，前台直接回收保持同步。MemGuard 保存的算法和同步/混合开关
仍会覆盖内核默认值。

已在 `.120` 真机写入 `boot_a` 并真重启：`compressor=zstd`、
`async_enabled=1`、128 MiB 压出与稀疏回读通过、异步批次实际触发、
`compress_fail`/`async_fail`/`oom_kill` 为 0。Wi‑Fi、移动数据和蓝牙驱动正常。
详见 [#90 验证记录](VERIFY-pulse2-r90.md)。

## #70b 改了什么

#70b 是 #70 的 boot 打包维护修复，**内核载荷仍是 #70**（`Image.r70` SHA-256 `03c44cecbb58654191d475b7881690f40efaa941c8608143bce0d1f62c582681`）。#70 的 boot header cmdline 为空，缺少 `memcomp.codec_wait=1`，MemGuard 在 `post-fs-data.sh` 写入的已保存 codec 会被忽略，系统回退到内核默认的 Zstd。

#70b 只把 boot header cmdline 改为：

```text
memcomp.compressor=lz4 memcomp.codec_wait=1
```

这样 MemGuard 可以在开机 30 秒窗口内写入保存的 LZ4/Zstd；如果模块没有写入，默认使用 LZ4。真机已验证 `boot_compressor=locked`、`compressor=lz4`、`async_enabled=unavailable`，128 MiB 匿名页压出及回读校验通过，Wi‑Fi、移动数据和蓝牙驱动正常。完整 boot SHA-256 为 `556861c8ac3d4c8d01813d8787277a0e04ca3b16e810d02c5e6e1771c3847101`。

## #70 改了什么

同步压缩、软件异步 worker 只分配 Zstd 编码区，每 CPU 解压只分配解码区。真机实测工作区由 **2,064 页降至 952 页**，节省 **4.34 MiB（约 54%）**。该数字只指工作区常驻内存。算法参数、回收策略和批次设置保持 #69 不变。

已在 `.120` 真机写入 `boot_a` 并正常重启，128 MiB 匿名页压出及回读校验通过。配置、符号和双 OEM 公钥通过构建核对。长时稳定性、保活、流畅度及功耗尚未专项对照。详见 [#70 验证与发布说明](RELEASE-pulse2-r70.md)。

### #69 基线

#69 以 #68 为基线，只改 `mm/vmscan.c` 的一处回收策略：`kswapd` 的 `sc->priority < DEF_PRIORITY - 2` 时，不再把 folio 交给软件异步批次，直接走同步 store；轻压后台仍保留异步。direct reclaim / `MADV_PAGEOUT` 原本就是同步，不受影响。压缩算法、批次容量、worker 数量、启动阈值、memcg 记账和回读路径都没有改。

ARM64 QEMU TCG，同一镜像、同一负载，四对反向顺序冷启动，全部逐页校验：

| 压力 | 基线 P99 | #69 P99 | 基线 P99.9 | #69 P99.9 | CPU 变化 |
|---|---:|---:|---:|---:|---:|
| 448 MiB + 64 MiB 文件，第一对 | 517.04 µs | **360.62 µs** | 990.75 µs | **577.04 µs** | +3.9% |
| 448 MiB + 64 MiB 文件，第二对 | 493.52 µs | **360.98 µs** | 902.67 µs | **585.86 µs** | +5.9% |
| 512 MiB 匿名，第一对 | 439.09 µs | **309.10 µs** | 725.86 µs | **475.76 µs** | +0.2% |
| 512 MiB 匿名，第二对 | 364.88 µs | **320.99 µs** | 614.35 µs | **507.73 µs** | +4.6% |

#69 在四轮高压回读中的 `async_batches` 均为 0，基线为 2,015–2,244 批；门控确实把紧急 `kswapd` 回收转成同步。P99 降低 12–30%，P99.9 降低 17–42%，代价是高压窗口约 4–6% 的 CPU。QEMU 不是手机功耗结论。

### #68 基线

#68 以 #66 正确性维护版为基线，改 8 个文件：reserve 同时携带 `struct mem_cgroup *`，record 销毁时直接 put；record 改用 1/2/4/8/16 页五档 `kmem_cache`；修复 `CONFIG_MEMCOMP_DEBUG_STATS=n` 编译。W1 三槽交叉中 seq CPU -2.66%、rand CPU -2.48%、rewrite CPU -0.35%，回读 P99/P99.9 无一致退化。

### #66 基线

#66 维护版修复 memcg IDR 锁的中断安全问题，以及 tmpfs 部分打洞或截短时边界页回读失败的处理。首版相对 #52 把 Zstd 默认档从 1 改为 `-1`，并把软件异步 worker 从 `WQ_UNBOUND` 改为绑定发起压缩的 CPU。真机 `_a` 槽已验收，Wi‑Fi、移动数据、蓝牙驱动和 Zstd 后台异步均正常。

---

## 与上游 memcomp 的区别

上游指 [nakixii/memcomp](https://github.com/nakixii/memcomp)（目标是 6.11 / 6.12）。本仓库是 6.1 移植，主要差异如下。

| 项目 | 上游 | 本移植 |
|---|---|---|
| 内核版本 | 6.11 / 6.12 | 6.1.157（OnePlusOSS SM8650） |
| 异步压缩后端 | 只用 `crypto_acomp`；申请失败就不启用异步 | 仍先走 acomp，无 zstd acomp 时回退到 Zstd + workqueue 软件池；#70 使用单向工作区 |
| 异步适用回收来源 | 不区分来源 | #90 允许 kswapd 在紧急回收时使用软件异步；直接回收、显式 `MADV_PAGEOUT` 保持同步 |
| 尾批策略 | 统一提交 | 扫描收尾且没有重叠机会的尾批直接同步存储 |
| 软件 worker 调度 | 没有软件 worker | 绑定到发起压缩的 CPU |
| kABI | `swap_info_struct` 新增 `memcomp_transport` 字段 | 不改结构体，按 `si->type` 用独立 transport 表，厂商模块 CRC 不变 |
| Zstd | 内核自带 1.5.x | 1.6.0，默认负档 |
| 大 folio 批量 unmap | v1-0009 / v1-0010 | 未接：6.1 只有 order-0 与 PMD THP，压缩页上限 16，这两条路径在当前配置下不可达 |
| 6.1 适配 | — | rmap unmap、shmem 条目、mincore、迁移挂点、workingset、memcg 回退等按 6.1 语义重写 |

代码来自上游的部分保留 GPL-2.0 和原版权声明；所有差异随源码包提供。

---

## 功能概览

内核版本串固定 `6.1.157-android14-11-o-gdb34703cc893`，**不加后缀**。`/system_dlkm/lib/modules/` 只有这一个目录名，加后缀会让 8 个 GKI 模块（`rfkill`、`tipc` 等）找不到，实测后果是 WiFi / 蓝牙 / 数据网全断。

- **内存**：memcomp（#90 boot cmdline 默认 Zstd 混合异步；算法重启生效，同步/混合即时生效）；MGLRU 默认开启；zram / zswap 关闭
- **压缩库**：LZ4 1.10.0（含 ARM64 v8 ASM 解压）、Zstd 1.6.0
- **稳定性**：唤醒锁无超时语义、alarmtimer 负差值限制、TCP `kfree_rcu`、PCIe PME 超时放宽、F2FS 越界修复、UFS 上游修复、SSG `blkg` 引用、TCP Brutal `.release`
- **网络**：BBRv3（默认仍 `cubic`）、TCP Brutal、BetterNet 的 netfilter 配置
- **IO / 隐藏**：SSG 调度器、hide 主线版
- **模块加载**：内嵌两张原厂 OEM 公钥，`CONFIG_LOCALVERSION` 对齐原厂

---

## 安装

### AK3（推荐）

在支持 AnyKernel3 的刷机工具里选 `Pulse2-AK3-RMX3888-17.0.0.120-90.zip`。

- #90 候选仅支持当前为 `_a` 槽、OTA 空闲且下次仍从 `_a` 启动；
- OTA 待切槽、快照合并或当前为 `_b` 时，安装器会退出；
- 按目标槽完整 boot 的 SHA-256 校验白名单（`.120` 原厂、Pulse1、白名单内的 Pulse2）；
- 支持从 #73、#70b、#70、#69 及白名单内的历史 Pulse2 版本升级，重复安装 #90 时直接退出；
- 只写 `boot_a`，写完回读校验。

### 手动 dd

```sh
test "$(adb shell getprop ro.boot.slot_suffix | tr -d '\r')" = _a || exit 1
adb push boot-pulse2-r90-full.img /data/local/tmp/ || exit 1
adb shell 'su -c "dd if=/data/local/tmp/boot-pulse2-r90-full.img of=/dev/block/by-name/boot_a bs=4M conv=fsync"' || exit 1
adb shell 'su -c "sha256sum /dev/block/by-name/boot_a"'
```

手动写入前先备份当前 boot 并确认 OTA 空闲。回读 SHA-256 为 `22d25086efa4c3af838066ae14282092118ffe61ed877c2cf1f434d7e1ee4908` 才可重启。

本机 bootloader 拒绝 `fastboot flash boot_*`（报 `Requested download size is more than max allowed`），`fastboot boot` 可用。仓库只提供 AK3 与 `dd` 两种刷入方式；回退时把备份写回同一个分区。

### 模块

启用 NoMount 元模块后刷 `Pulse-Kernel-Addon-v1.6.0.zip`。它只在 `ro.product.model = RMX3888` 上生效，合并原 MemGuard 和主动回收：

- 生成 `sys_osense_memory_config.xml` 与 `sys_memory_nirvana_config.xml` 两份配置，屏蔽厂商主动 trim / 释放 / swap / cMem 对 memcomp 的干扰，同时保留厂商交换、相机丢页缓存和 Nirvana 后台排名；
- 通过 cgroup v2 `memory.reclaim` 对冷后台工作集做小批量主动回收，默认 `enabled=1`，沿用原模块的阈值、冷却和时间窗口；
- WebUI 单页显示物理内存、Memcomp、厂商屏蔽、主动回收状态和控制项，不再有独立回收页；
- 安装时自动停用旧的 `pulse_bg_retention` 与 `pulse_active_reclaim`，保留目录用于回退；卸载新模块时只恢复此前确被它停用的旧模块。

旧版 `Pulse-MemGuard-v1.5.0.zip` 仍保留在 #90 Release，仅用于回退或历史对照。模块源码、构建说明和许可证见 [`addon-v1.6.0/README.md`](addon-v1.6.0/README.md)，验证记录见 [`VERIFY-addon-v1.6.0.md`](VERIFY-addon-v1.6.0.md)。

模块 ZIP SHA-256：`153581846d45b732f8ed55fffa63a95af41a2232c6d0dfbd52b2576262ac9b6f`。主动回收是实验功能，未做长期稳定性、保活、功耗和帧时间专项；不要把它当成已证明的日用收益。

---

## 历史验证记录 · #69

| 项 | 结果 |
|---|---|
| 构建 | `#69 SMP PREEMPT Mon Nov 30 19:30:00 CST 2026`；`uname -r` 保持 `6.1.157-android14-11-o-gdb34703cc893` |
| 高压回读 | 四对反向顺序冷启动：P99 降低 12–30%，P99.9 降低 17–42%；高压 CPU +0.2% 到 +5.9% |
| KUnit | #68 基线 x86_64 + KVM，131 项：126 通过、5 跳过、0 失败；#69 只改 vmscan 门控 |
| 符号 | `vmlinux.symvers` 与 #68 逐字节相同（SHA-256 `d5d991e9…`）；三套厂商模块闸门 CRC mismatch 0 |
| 证书 | 两张 OEM 公钥都在 `cert_list` 与 `Image` 内 |
| 真机 | `dd` 写 `_a`，回读 SHA-256 `2df5d10b…`；真重启 `boot_completed=1`；`lsmod` 629，`wlan0`/`rmnet_data0` UP，modem `ONLINE`；`compressor=zstd`，`async_enabled=1` |
| 数据完整性 | 128 MiB 匿名页压出后 RSS 130,952 → 12 页，回读与稀疏回读均通过 |
| 未覆盖 | 无应用保活、深睡、功耗、蓝牙配对和独立移动数据流量实测；无 W2/W3 压力复测 |

历史 #66 真机记录：`_a` 槽 `dd` 写入并真重启 `boot_completed=1`；`wlan0`、`rmnet_data0` UP，modem `ONLINE`，`ping 223.5.5.5` 0% 丢包；`lsmod` 629；Zstd 后台异步正常。

历史版本（`#29`–`#70b`）的完整验证记录保留在各自的发布标签和仓库 `RELEASE-*.md` 中。

---

## 已知问题

- 测试版，务必备份原厂 boot。
- `mincore()` 会把纯 RAM 的有效压缩条目报为驻留，判断回收要看 RSS 和 memcomp 统计。
- 关闭 zram 后，依赖内核 zram API 的厂商模块不加载（hybridswap 等）。
- 三个 OPPO 私有模块因公开源码缺导出无法加载：`oplus_bsp_sched_ext`、`oplus_bsp_game_opt`、`oplus_bsp_mm_ermreclaimd`。
- 软件异步与同步压缩的 CPU 预算独立，极端负载下可能叠加。

---

## 版本历史

| 版本 | 说明 |
|---|---|
| `#29`–`#41` | PAGEOUT/COLD、UFFDIO_MOVE、tmpfs 发布、大 folio token、workingset 等移植修复 |
| `#45` | 8 项全量审计修复（tmpfs 边界、vmscan、证书、SSG、F2FS、alarm、UFS、Brutal） |
| `#46` | 软件异步只用于 kswapd，direct reclaim 走同步 |
| `#47` | 尾批同步存储，减少无效等批 |
| `#51` | 取消运行时算法切换，改为重启生效 |
| `#52` | Zstd 1.6.0 |
| `#66` | Zstd 默认负档 + 软件 worker 绑定扫描 CPU |
| `#68` | reserve 携带 memcg 指针 + record 专用 kmem_cache；修复 `DEBUG_STATS=n` 编译；离线 W1 约 -2.5% CPU |
| `#69` | 紧急 kswapd 回收改同步，轻压后台保留异步；四对高压回读 P99 降低 12–30% |
| `#70` | Zstd 工作区单向分配，真机节省 4.34 MiB；回收策略不变 |
| `#70b` | boot cmdline 补 `memcomp.codec_wait=1`，修复 MemGuard codec 持久化；内核载荷仍是 #70 |
| `#90` | 持久批次、提前归还、部分收割、紧急异步，以及缺页等待期多余 folio 引用修复；真机默认 Zstd 混合异步 |

---

## 来源与许可

| 来源 | 用途 |
|---|---|
| [OnePlusOSS/android_kernel_common_oneplus_sm8635](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635) @ `oneplus/sm8635_b_16.0.0_nord_5` | 内核基线（GPL-2.0） |
| [nakixii/memcomp](https://github.com/nakixii/memcomp) | memcomp 上游实现（GPL-2.0） |
| [cctv18/oppo_oplus_realme_sm8650](https://github.com/cctv18/oppo_oplus_realme_sm8650) | LZ4 / zstd / BBRv3 / TCP Brutal / SSG / hide / f2fs 补丁参考 |
| [ferstar/kernel_manifest](https://github.com/ferstar/kernel_manifest) | PAGEOUT/COLD 修复、Zstd 1.6.0 升级、WebUI 数据项参考 |
| Linux stable 上游提交 | UFS 修复 |
| 本地 141 时期存档 | SSG 修复版 |
| [osm0sis/AnyKernel3](https://github.com/osm0sis/AnyKernel3) | AK3 模板，槽位逻辑参考 Natsu 的 AK3 |

原创内核补丁、构建/发布脚本、附加模块与文档：GPL-2.0-only，见 [LICENSE](LICENSE) 与 [NOTICE](NOTICE)。内核补丁同时保留所修改文件的原始许可证；字体（Inter、Source Han Sans SC、Noto Sans SC）为 SIL OFL-1.1，见 `addon-v1.6.0/webroot/OFL-*.txt`。二次分发请保留原始来源和许可证。
