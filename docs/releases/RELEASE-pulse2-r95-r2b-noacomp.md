# Pulse2 #95 · R2-B 同步执行实验版

适用于真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17 `RMX3888_17.0.0.120(CN01)`）。

这是一个用于尝试替代当前 #95 Batch8 的实验性 Pre-release，验证删除软件异步执行后的逐页同步和 8 页同步批量路径。默认执行方式仍是逐页同步。

## 两个构建

| 版本 | 编译方式 | 验证范围 |
|---|---|---|
| AutoFDO 版 | ThinLTO + AutoFDO | 已刷入真机 `boot_a` 并完成 8 页批量测试 |
| ThinLTO 版 | ThinLTO | 离线构建与功能回归；未刷入真机 |

两版使用同一份源码、同一份配置。配置差异只有 `CONFIG_AUTOFDO_CLANG`，两版 `vmlinux.symvers` 都是 15,610 行且哈希一致。

## 本版改动

- 删除 Memcomp 软件 workqueue 异步池、异步请求、异步 KUnit 和不可达硬件 acomp 池。
- `async_enabled` 固定返回 `unavailable`，写 1 返回 `EOPNOTSUPP`；`async_proactive` 固定 0；`exec_mode=async` 返回 `EOPNOTSUPP`。
- 保留逐页同步、同步批量、共享 reclaim context、ctxfix、partial/tail flush、失败回滚和 PGSTEAL 补记。
- `memcomp_deferred` 从联合体版 344 B 缩减到 208 B。
- 移除 Memcomp 对 `CRYPTO_ACOMP2` 的直接 Kconfig select；最终配置仍可能由 `CRYPTO_MANAGER2` 保留 acomp，不能据此说移除了整个 acomp 子系统。
- 保留 ThinLTO、AutoFDO、CFI、SCS、PGO/BOLT 构建路线和既有厂商兼容修复。

## 架构与批量说明

<img src="https://raw.githubusercontent.com/ltcdz5/gt5pro-pulse-kernel/pulse2-r95-r2b-noacomp/assets/memcomp-reclaim-architecture-r2b.svg" alt="Pulse Kernel memcomp 内存回收执行架构" width="100%">

外层虚线框表示操作系统内存管理范围，内核回收是其中一部分。

执行模式、批量回收和 Addon 切换方式沿用上一版说明，不再重复展开：

[Pulse2 #95 8 页批量同步实验版说明](https://github.com/ltcdz5/gt5pro-pulse-kernel/blob/pulse2-r95-batch8/RELEASE-pulse2-r95-batch8.md)

本版只在此基础上删除软件异步执行和 Memcomp 对 acomp 的直接依赖。默认仍是逐页同步，8 页批量需要手动切换。

## 实测结果

### 8 页回收，三对交替

设备 RMX3888，活动槽 `_a`，ColorOS 17 `RMX3888_17.0.0.120(CN01)`。测试时 cpu0-7 的 scaling min/max 均达到对应 cpuinfo max，且每轮测试前复核一致。测试暂停 Addon 主动回收控制器，使用 1 GiB 数据集、`memory.reclaim` 992 MiB、page/batch 交替三轮，整页数据校验。

| 模式 | 回收时间 | requester CPU | pgsteal | 批次计数 | 完整性 |
|---|---:|---:|---:|---:|---:|
| 逐页同步 | 983.048 / 950.385 / 984.940 ms | 979.030 / 946.438 / 980.920 ms | 255296 / 255296 / 255296 | 0 / 0 / 0 | 3/3 PASS |
| 8 页批量同步 | 917.496 / 927.636 / 935.650 ms | 913.554 / 923.782 / 931.826 ms | 255296 / 255296 / 255296 | 31912 批 / 255296 页 | 3/3 PASS |

page 均值 972.79 ms，batch 均值 926.93 ms；batch 回收时间低约 4.7%，requester CPU 低约 4.7%。page 轮批次增量为 0，batch 轮批次计数与 pgsteal 对齐，说明两种执行路径没有串用。

### 32 页参考

此前 32 页参考轮在频率已调整好的条件下为 page 199.886 ms、batch 168.119 ms。该轮使用 256 MiB 数据集和首字节校验，本轮使用 1 GiB 和整页校验，不能直接换算成 8 页与 32 页的固定退化幅度，只保留为方向参考。

### 测试解读

**优势**

- 8 页批量在三对 1 GiB 对照中稳定快于逐页同步，均值约快 4.7%，requester CPU 也低约 4.7%。
- 三对 page 轮的批次增量均为 0，batch 轮均为 31912 批 / 255296 页，路径区分清楚，没有出现模式串用。
- 六轮整页回读全部通过，`pgsteal` 与批次页数对齐，`pswpout` 为 0，短测没有发现数据完整性问题。
- R2-B 删除了软件异步 worker 和异步池，后台回收不再依赖独立 worker；这部分收益是架构简化，不依赖 8 页批量本身的吞吐提升。

**代价与限制**

- 8 页批量相对逐页只有约 4.7% 的短测优势，幅度不大，不能据此认定日常体验一定更好。
- 32 页参考轮在 256 MiB 下曾达到约 15.9% 的优势，但数据集、校验方式和轮次不同，不能直接拿来证明 32 页更好或 8 页更差。
- 批量仍然把若干页保持在“已 unmap、尚未完成 store”的窗口内，可能影响同时发生的缺页回读；本轮没有测前台帧时间、PSI 或长尾延迟。
- 8 页不是默认模式，需要 Addon 手动切换；如果日常使用中没有稳定收益，逐页同步仍是更保守的选择。
- 本轮只覆盖 1 GiB 单负载，未覆盖高存储压力、混合回收域、功耗、温升和长期保活。

## 已知限制

- 8 页批量目前只证明能降低后台回收成本，前台帧时间、功耗和长期保活未完成专项验证。
- 软件异步已删除，不提供 async 实验模式。
- 仅在真我 GT5 Pro / ColorOS 17 `.120` 上适配。其他机型或固件不要直接刷入。
- `boot` 的 AVB 元数据继承自底包，不代表原厂签名验证通过。
- 刷写前备份当前 `boot`，风险自行承担。

## 文件说明

| 文件 | 用途 |
|---|---|
| `Pulse2-AK3-RMX3888-17.0.0.120-95-r2b-noacomp-afdo.zip` | AutoFDO 内核 AK3 刷机包 |
| `Pulse2-AK3-RMX3888-17.0.0.120-95-r2b-noacomp-nonafdo.zip` | ThinLTO 对照内核 AK3 刷机包 |
| `boot-pulse2-r95-afdo-r2b-noacomp-8p-full.img` | AutoFDO 完整 boot 镜像，手动 `dd` 使用 |
| `boot-pulse2-r95-afdo-r2b-noacomp-8p-small.img` | AutoFDO 精简 boot，仅供有分区大小限制的工具 |
| `boot-pulse2-r95-nonafdo-r2b-noacomp-8p-full.img` | ThinLTO 完整 boot 镜像 |
| `boot-pulse2-r95-nonafdo-r2b-noacomp-8p-small.img` | ThinLTO 精简 boot |
| `Pulse-Kernel-Addon-v1.9.4.zip` | 配套 KernelSU / APatch 附加模块，适配 R2-B |
| `RELEASE-pulse2-r95-r2b-noacomp.md` | 本说明 |
| `SHA256SUMS` | 全部附件的 SHA-256 |

## 刷入后确认

```sh
adb shell getprop sys.boot_completed
adb shell getprop ro.boot.slot_suffix
adb shell uname -v
adb shell uname -r
adb shell su -c 'cat /sys/kernel/mm/memcomp/exec_mode'
adb shell su -c 'cat /sys/kernel/mm/memcomp/sync_batch'
adb shell su -c 'cat /proc/cmdline'
```

AutoFDO 版应看到 `#95-afdo-r2b-noacomp`，非 AFDO 版应看到 `#95-nonafdo-r2b-noacomp`。`uname -r` 必须保持 `6.1.157-android14-11-o-gdb34703cc893`。cmdline 应包含 `memcomp.sync_batch_pages=8`，默认 `exec_mode` 为 `page`。

## 校验值

见 `SHA256SUMS`。
