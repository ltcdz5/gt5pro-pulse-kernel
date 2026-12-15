# Pulse2 #95 8 页批量同步实验版验证记录

日期：2026-12-12

## 构建产物

| 文件 | SHA-256 |
|---|---|
| `Image.r95-batch8-afdo` | `c82505fb02e98c77e0a235444ade91a0b408a34e4ef6286e459348adeb05eb6b` |
| `Image.r95-batch8-nonafdo` | `c7e45e2d07c5689a5d66708f35bac401563902449d3b3e7cdb8ee5cb6a99fde7` |
| `boot-pulse2-r95-batch8-afdo-full.img` | `bd2b175faf55366c510b029ff4ebf0e894c7bcda1b0c307d0267e80c3b127b4b` |
| `boot-pulse2-r95-batch8-afdo-small.img` | `1fd5fb85bfeab3e9026e94a57dcdf9d92cfd21ed6d9f90e12d0b39d0ea4ade7c` |
| `boot-pulse2-r95-batch8-nonafdo-full.img` | `899b708e38b7552b72ff30f31f29cfb82b8acb5015a71f6ca814d48a04909df4` |
| `boot-pulse2-r95-batch8-nonafdo-small.img` | `f625b271ad7fd290056a865adeea84b75732e1c6e6558a2bf46dd6a5dbd68515` |
| `config.r95-batch8-afdo` | `53a9cc4a55fa04d1a8448ac8935f5d314006c70cd5e007159eee3d9098ed84d0` |
| `config.r95-batch8-nonafdo` | `c5592c4e15add82540bb05ae186f33b2060a2d7aa94dac0c74eeeb4362fc4d95` |
| `vmlinux.symvers-r95-batch8` | `c103c470fb6232a37e3413085c8e8e74d738cb77259dd2f27a1beed8c7a0f6c0` |

## 配置和符号

- 两版配置只有 `CONFIG_AUTOFDO_CLANG` 不同。
- 两版 `vmlinux.symvers` 均为 15,610 行，哈希完全一致。
- 两个 Image 的 `uname -r` 均保持 `6.1.157-android14-11-o-gdb34703cc893`。
- 两个完整 boot 的内嵌 kernel 与对应 Image 的 MD5 一致。
- 两个完整 boot 的 cmdline 都包含 `memcomp.sync_batch_pages=8`。

## 架构简化

- 同步批量路径不申请 workqueue worker、异步池、fill/busy 双缓冲或 `flush_work()` 生命周期保护。
- 一个批量只持有一个 reclaim context，批次内先 unmap，再统一压缩和 zsmalloc 存储。
- `memcomp_deferred` 的同步 batch 与异步 fill/busy 改为联合体，`pahole` 实测每次扫描的结构体由 384 B 缩减至 344 B。
- 软件异步保留为独立旧路径，默认关闭，不参与推荐执行路径。

## QEMU 非 AFDO 回归

4 vCPU、40 MiB 工作集、8 MiB 请求，page/batch 各 3 轮：

| 轮次 | page 墙钟 | page requester CPU | batch 墙钟 | batch requester CPU |
|---|---:|---:|---:|---:|
| 1 | 333.121 ms | 326.169 ms | 251.412 ms | 246.415 ms |
| 2 | 335.286 ms | 328.470 ms | 250.374 ms | 245.410 ms |
| 3 | 343.554 ms | 336.325 ms | 284.570 ms | 275.199 ms |

- 6 轮全部 `INTEGRITY PASS`。
- 每轮 `pgsteal` 增量均为 2,432 页，`pswpout` 为 0。
- batch 组的 `CTX_DELTA pages=8`，确认实际使用 8 页批次。
- 无 panic、Oops、CFI failure、OOM 或真实 swap。

QEMU 只证明功能、配置和完整性，不能当作真机性能数据。

## 真机 AFDO 验证

- 设备：RMX3888，ColorOS 17 `RMX3888_17.0.0.120(CN01)`；活动槽 `_a`。
- 已刷入 `boot_a`，boot SHA-256 为 `bd2b175faf55366c510b029ff4ebf0e894c7bcda1b0c307d0267e80c3b127b4b`。
- `uname -v` 为 `#95-afdo-sync-batch-unified-union2-test`。
- 5 GiB 两轮：逐页加权 627.6 MiB/s，8 页批量加权 694.6 MiB/s；回收线程 CPU 16.015 s vs 14.474 s。
- 6 对并发读：逐页回收线程 CPU 384.2 ms，批量 341.0 ms；目标 memcg `pgsteal` 分别为 60,079 / 60,106 页；慢读率 1.78% vs 2.21%。
- 所有回读通过，没有 OOM、panic、Oops 或 CFI failure。

## Addon 1.9.3

- ZIP：`Pulse-Kernel-Addon-v1.9.3.zip`
- SHA-256：`78ca9891f0c702263310d015332a7268768c256288436363a12fcd76f7149185`
- ARM64 daemon SHA-256：`995985f25c48fac2663961c627508732987de88ab22c338f164869829abebc57`
- `profiles-mock` PASS，WebUI Playwright PASS，host self-test PASS。
- NoMount 已真机验证：规则表把两份 XML 映射到 `pulse_kernel_addon`，实际文件哈希一致。
- Hybrid Mount 6.2.6 默认 OverlayFS 已真机验证：`pulse_kernel_addon` 在 overlay 模块列表中，`/my_stock/etc` 的活动挂载 lowerdir 包含模块目录，实际文件哈希一致。
- Addon 1.9.3 起使用模块树内的 `my_stock/` 生成方式，不再调用单一元模块专用命令。NoMount-Suite、ZeroMount 依据上游源码默认处理该分区；Magic Mount-rs 的 `Tools-cx-app` 版本需要配置 `extra_mount=my_stock`。

## 未完成验证

- 非 AFDO 版未刷入真机，仅完成 QEMU 功能回归。
- 8 页批量尚未完成前台帧时间、功耗、温升和长期保活专项。
- 并发读夹具里慢读率目前尚未观察到稳定的改善或退化。
