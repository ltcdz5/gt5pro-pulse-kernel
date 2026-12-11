# Pulse2 #95 · 8 页批量同步实验版

适用于真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17 `RMX3888_17.0.0.120(CN01)`）。

这是一个推荐尝试的实验性 Pre-release，适合希望测试更低后台回收成本的用户。默认执行方式仍是逐页同步；需要时可以手动切换到 8 页同步批量。

## 两个构建

| 版本 | 编译方式 | 验证范围 |
|---|---|---|
| AutoFDO 版 | ThinLTO + AutoFDO | 已刷入真机 `boot_a` 并完成 8 页批量测试 |
| ThinLTO 版 | ThinLTO | 离线启动与功能回归；未刷入真机 |

两版使用同一份源码、同一份配置。配置差异只有 `CONFIG_AUTOFDO_CLANG`，两版 `vmlinux.symvers` 都是 15,610 行且哈希一致。

## 本版改动

- 增加逐页同步与同步批量共用的执行路径，不再依赖软件异步池完成批量回收。
- 批量深度由内核启动参数决定；本版两个 boot 使用 `memcomp.sync_batch_pages=8`。
- 默认 `exec_mode=page`。在 Addon 中手动切换到批量模式后，内核才会使用 8 页批次。
- 保留 ThinLTO、AutoFDO、CFI、SCS、PGO/BOLT 构建路线和既有厂商兼容修复。
- 配套 Addon 1.9.3：更新 WebUI，批量模式不再写死 32 页。

## 深度简化架构实现

本版的重点不只是把 32 页改成 8 页，而是把同步批量从旧的异步框架里拆出来：

- 批量路径不再申请 workqueue worker、异步池、fill/busy 双缓冲或 `flush_work()` 生命周期保护；
- 一个批量只持有一个 reclaim context，批次内先 unmap，再统一压缩和 zsmalloc 存储；
- `memcomp_deferred` 中互斥的同步 batch 与异步 fill/busy 改为联合体，每次扫描的结构体由 384 B 缩减至 344 B；
- 软件异步保留为独立的旧路径，默认关闭，不再作为批量实现的底座；
- 默认逐页同步保持最保守路径，批量只在手动切换后启用。

这样做的目标是减少执行路径、中间缓冲和状态管理，而不是在旧异步结构上继续叠加补丁。

## 附加模块与元模块

从 Addon 1.9.3 起，厂商内存配置改为在模块树内生成顶层 `my_stock/` 文件，再由支持该分区的元模块统一挂载；不再调用某一个元模块的专用 CLI，也不再依赖单一元模块的实现。

- NoMount、Hybrid Mount 已完成真机挂载验证。
- NoMount-Suite、ZeroMount 的上游实现默认处理 `my_stock`。
- Magic Mount-rs 的 `Tools-cx-app` 版本需要在 `extra_mount` 中加入 `my_stock`；`KernelSU-Modules-Repo` 版本和官方 `meta-overlayfs` 不支持当前顶层布局。
- 多个模块提供同名 `my_stock/etc/extension/*.xml` 时可能发生共存冲突；需要固定来源时，禁用或在元模块中排除另一个同路径模块。

## 批量回收是什么

这里的“批量回收”指一次 `memory.reclaim` 扫描中，先连续 unmap 最多 8 个匿名页，再统一执行压缩和 zsmalloc 存储，而不是每处理一页就立即压缩和存储。它仍然是同步路径：请求返回时，本批压缩数据已完成内存存储，不会转到后台 worker。

在附加模块 WebUI 的“执行模式 / 压缩执行方式”中选择“批量同步”；新内核会显示为“MSB 批量”。对应配置是 `compression=batch`，写入内核的是 `exec_mode=batch`。默认选项是“逐页同步”，对应 `compression=sync` 和 `exec_mode=page`。

## 执行模式

| 模式 | 默认状态 | 建议 |
|---|---|---|
| 逐页同步 `page` | 是 | 日常默认，行为最保守 |
| 8 页批量同步 `batch` | 否 | 推荐尝试；用于降低后台回收 CPU 成本 |
| 软件异步 `async` | 否 | 不建议开启；现有软件异步路径已基本放弃，仅保留兼容入口供实验 |

## 软件异步状态

软件异步回收在本版中已基本放弃：默认关闭，不推荐开启，也不属于本版推荐尝试的范围。保留它只是为了兼容旧配置和继续做架构实验；新的批量和逐页路径都不依赖异步 worker。

## 实测结果

### 5 GiB 回收，两轮

| 模式 | 加权回收吞吐 | 累计回收线程 CPU |
|---|---:|---:|
| 逐页同步 | 627.6 MiB/s | 16.015 s |
| 8 页批量同步 | 694.6 MiB/s | 14.474 s |

批量路径加权吞吐高约 10.7%，回收线程 CPU 低约 9.6%。两轮共四轮回读全部通过，压缩比基本一致。

### 旧 32 页三模式对照

这组数据来自更早的 32 页批量版本，不能和上面的 8 页结果混合计算；放在这里是为了完整展示软件异步的成本。

| 调度组 | 模式 | 加权回收 | 回收线程 CPU |
|---|---|---:|---:|
| 第一组 | 逐页同步 | 537.5 MiB/s | 18,761.374 ms |
| 第一组 | 32 页批量同步 | 508.3 MiB/s | 19,757.844 ms |
| 第一组 | 软件异步 | 256.3 MiB/s | 25,447.878 ms |
| 第二组 | 逐页同步 | 610.6 MiB/s | 16,384.738 ms |
| 第二组 | 32 页批量同步 | 592.5 MiB/s | 16,729.743 ms |
| 第二组 | 软件异步 | 265.4 MiB/s | 25,525.006 ms |

表中软件异步的“回收线程 CPU”只统计发起回收的线程，未包含 workqueue worker 的 CPU；异步路径的实际总 CPU 开销高于表中数值。

软件异步在两组的吞吐都只有逐页同步的一半左右，回收线程 CPU 明显更高。这个结果支持把软件异步从默认路径中移除，而不是继续把它作为日常回收方式。

### 并发读，6 对

| 模式 | 回收墙钟 | 回收线程 CPU | 目标 memcg pgsteal | 慢读率 |
|---|---:|---:|---:|---:|
| 逐页同步 | 392.7 ms | 384.2 ms | 60,079 页 | 1.78% |
| 8 页批量同步 | 349.3 ms | 341.0 ms | 60,106 页 | 2.21% |

批量路径单位回收成本低约 11.3%。PSI 和慢读率目前尚未观察到稳定的改善或退化；短时 PSI 测试还出现过相反方向，且未同时记录 `pgsteal`，不作为收益证据。

总结：批量同步的主要优点是降低后台回收线程 CPU 成本并提高回收吞吐；目前尚未验证前台帧时间、功耗、长期保活、温升和高存储压力下的稳定性，慢读率也尚未观察到稳定的改善或退化。

## 已知限制

- 8 页批量目前只证明能降低后台回收成本，前台帧时间、功耗和长期保活未完成专项验证。
- 软件异步回收已基本放弃，仅保留兼容和实验入口；默认关闭，不建议开启。
- 多个模块同时提供同名 `my_stock/etc/extension/*.xml` 时，不同元模块可能选择不同来源。需要固定来源时，禁用或在元模块中排除其他同路径模块。
- 仅在真我 GT5 Pro / ColorOS 17 `.120` 上适配。其他机型或固件不要直接刷入。
- `boot` 的 AVB 元数据继承自底包，不代表原厂签名验证通过。
- 刷写前备份当前 `boot`，风险自行承担。

## 文件说明

| 文件 | 用途 |
|---|---|
| `Pulse2-AK3-RMX3888-17.0.0.120-95-batch8-afdo.zip` | AutoFDO 内核 AK3 刷机包 |
| `Pulse2-AK3-RMX3888-17.0.0.120-95-batch8-nonafdo.zip` | ThinLTO 对照内核 AK3 刷机包 |
| `boot-pulse2-r95-batch8-*-full.img` | 完整 boot 镜像，手动 `dd` 使用 |
| `boot-pulse2-r95-batch8-*-small.img` | 精简 boot，仅供有分区大小限制的工具 |
| `Pulse-Kernel-Addon-v1.9.3.zip` | 配套 KernelSU / APatch 附加模块 |
| `pulse2-r95-batch8-source.tar.gz` | 完整源码、配置、符号表、profile、补丁和构建说明 |
| `sha256sums-r95-batch8.txt` | 全部附件的 SHA-256 |

## 刷入后确认

```sh
adb shell getprop sys.boot_completed
adb shell getprop ro.boot.slot_suffix
adb shell uname -v
adb shell uname -r
adb shell su -c 'cat /sys/kernel/mm/memcomp/exec_mode'
adb shell su -c 'cat /sys/kernel/mm/memcomp/sync_batch'
```

AutoFDO 版应看到 `#95-afdo-sync-batch-unified-union2-test`，非 AFDO 版应看到 `#95-nonafdo-sync-batch-union2-test`。`uname -r` 必须保持 `6.1.157-android14-11-o-gdb34703cc893`。

## 校验值

见 `sha256sums-r95-batch8.txt`。

