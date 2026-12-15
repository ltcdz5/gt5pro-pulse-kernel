# Pulse2 #91 · 主动回收异步执行与 Addon v1.7.0

以 Pulse2 #90 为基线，把 cgroup v2 `memory.reclaim` 的主动回收接入 Memcomp 已有的持久批次与混合异步执行路径。内核只改 3 个生产文件，`.config` 与 `vmlinux.symvers` 和 #90 逐字节一致，没有新增或删除导出符号。

**数据口径：** 下面的性能数字来自 PC 上的 ARM64 QEMU TCG，不是手机真机帧时间或功耗数据。单轮或小样本只用于日用选择参考，不能外推为整机长期表现。

## 核心改动

- **主动回收复用异步执行**：`memory.reclaim` 在 `async_proactive=1` 时进入 Memcomp 的 fill/busy 双缓冲；扫描与 Zstd 压缩流水线重叠。
- **目标收割**：完成回收量加排队页达到 `nr_to_reclaim` 后立即 finish，避免把 32 MiB 请求放大到约 75 MiB。
- **运行时开关**：`/sys/kernel/mm/memcomp/async_proactive` 可读写；Addon 启停主动回收时自动开关，停用后立即回到同步路径。
- **并发安全审计**：`async_proactive` 的热路径读取改为 `READ_ONCE()`，与 `WRITE_ONCE()` 配对。
- **回退语义保留**：direct reclaim、`MADV_PAGEOUT` 及异步池不足或失败时继续走同步存储；数据完整性和生命周期语义不变。
- **Addon 联动**：Pulse Kernel Addon v1.7.0 适配内核原生异步能力；卸载时清理 `async_proactive`；移除安装器中不存在的 `reclaim-status.sh` 权限设置。

## 性能对照（ARM64 QEMU TCG，非真机）

### 单 memcg，同步 / 异步各 3 对

| 指标 | 同步中位数 | 异步中位数 | 变化 |
|---|---:|---:|---:|
| `memory.reclaim` 回收延迟 | 1.183 s | 0.939 s | **−20.6%** |
| 发起线程 CPU | 1.155 s | 0.833 s | **−27.9%** |
| 全系统忙碌 CPU | 1.17 s | 0.95 s | **−18.8%** |
| 实际净减少量 | 37.49 MB | 37.22 MB | −0.7% |

异步组：`async_batches=290`、`async_payloads=9,243`、`pending_pages=0`。

### 双 memcg 并发

- 回收延迟：同步约 `2.21–2.24 s`，异步约 `1.74–1.77 s`，约 **−21%**。
- 请求 CPU：同步约 `2.11–2.15 s`，异步约 `1.54–1.56 s`，约 **−27%**。
- 两个 memcg 各释放约 37 MB；第一阶段只回收 A 时 B 基本不变，跨 memcg 归属正确。
- 异步组：`async_batches=864`、`async_payloads=27,539`、`pool_empty=65`、`pending_pages=0`。

## 审计发现与修复

- `async_proactive` 数据竞争：热路径普通读取改为 `READ_ONCE()`，重新构建并刷入最终 #91。
- Addon `customize.sh` 残留不存在的 `webroot/reclaim-status.sh` 权限设置，已删除。
- Addon `uninstall.sh` 未清理内核开关，已增加写入 `async_proactive=0`。
- 持久批次预算放大：加入目标收割点后，实际释放量与同步请求基本一致。

## AK3 更新（2026-12-05，同版本替换）

`pulse2-r91` 的 AK3 安装包已替换，内核版本号和 Release 版本号保持不变。旧安装器对精确设备型号、完整 boot SHA 白名单和分区大小限制过严，部分 `.120` 设备或 Recovery 环境会误报失败。新安装器改为：

- 只要求 Oplus 平台：任一厂商属性为 `oplus` 即通过；
- 要求 Android 17；
- 要求目标 `boot` 内嵌 Linux 内核版本不低于 `6.1.157`；
- 当前 `boot` 的 SHA-256 只打印提示，不再阻止刷入；包内 `pulse2-boot.img` 的 SHA-256 仍强校验；
- 分区大小只打印，不作为拒绝条件；OTA 和槽位判定保持不变；
- 支持 Kernel Flasher 与 Recovery（Recovery 仅完成脚本级静态验证，尚未实机刷写）。

新 AK3 SHA-256：`df7db2c9d9eb5111937a28e1495d0e6559a397ffd88b7707098653afb94d7e30`，大小 `15,932,347` 字节。原 `77d7f31e…` 包已下架，请重新下载。

## 产物与校验

| 文件 | SHA-256 |
|---|---|
| `Image.r91` | `1457a9af974e7241dacf6a957a2ce77f9b277f009d954782689a70467339e336` |
| `boot-pulse2-r91-full.img` | `2d55e7b0a33fa671ee8519378cf7645055fa4498f0201bc0983b288268efdc88` |
| `boot-pulse2-r91-small.img` | `2aae315ff4bc70d4fa0b2efbcd37e874b7bf380baacb286ed06cd15b7507ccd5` |
| `Pulse2-AK3-RMX3888-17.0.0.120-91.zip` | `df7db2c9d9eb5111937a28e1495d0e6559a397ffd88b7707098653afb94d7e30` |
| `Pulse-Kernel-Addon-v1.7.0.zip` | `fbe62a40b4e33a43a5bb9e53cd29d2a71cc8547d2d9e5bce9febeb0ccf154028` |
| `Pulse-Kernel-Addon-v1.7.0-source.tar.gz` | `cb82670e9e68fc9ddbed2389dd6a29f0709a68dd03030780f8a2f02aa8a5b807` |
| `pulse2-r91-source.tar.gz` | `08790aeb5c25a4867ff5bd3d05643dac54881f2a8220998f5b73ab56243b1762` |
| `config.pulse2-r91` | `6cb65070669e977ebce890be59624aba913c006b17a4932fc55843fa689b4f9c` |
| `vmlinux.symvers-r91` | `d5d991e9922270dc398f0f1486afae5336c553ccda802d7a734689cc52b8f0a6` |

源码包和 Addon 源码包另附 `sha256sums-r91.txt`、`sha256sums-addon-v1.7.0.txt`。

## 真机状态

已在真我 GT5 Pro（RMX3888 / ColorOS 17 `RMX3888_17.0.0.120(CN01)`）`_a` 槽写入最终 #91 并重启：

- `uname -v`：`#91 SMP PREEMPT Sat Dec 5 04:05:06 CST 2026`
- `compressor=zstd`、`async_enabled=1`、`async_proactive=1`
- Pulse Kernel Addon v1.7.0 已生效，主动回收 `enabled=1`

真机尚未做长期稳定性、60 应用保活、深睡、功耗和帧时间专项。`memory.reclaim` 异步批次共享全局异步池，并发很高时可能出现 `pool_empty` 并自动回退同步。`async_proactive` 是运行时状态，重启后由 Addon 根据主动回收配置恢复。

## 下载与回退

- `Pulse2-AK3-RMX3888-17.0.0.120-91.zip`：AK3 安装包（2026-12-05 放宽校验版），不自动备份。
- `boot-pulse2-r91-full.img`：完整 boot；`boot-pulse2-r91-small.img`：仅用于临时引导。完整 boot 沿用底包 AVB 元数据，不代表通过原厂签名验证。
- `pulse2-r91-source.tar.gz`：对应内核源码、构建脚本、配置、累计补丁及 Addon v1.7.0 源码。
- `Pulse-Kernel-Addon-v1.7.0.zip`：配套 KernelSU 模块。
- 回退：刷前备份目标槽 boot；本地保留 `boot-pulse2-r90-base.img`，SHA-256 `22d25086efa4c3af838066ae14282092118ffe61ed877c2cf1f434d7e1ee4908`。

仅供学习交流与个人测试开发。刷写风险自行承担。
