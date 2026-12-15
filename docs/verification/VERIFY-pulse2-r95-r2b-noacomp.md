# Pulse2 #95 R2-B 同步执行实验版验证记录

日期：2026-12-13

## 构建产物

| 文件 | SHA-256 |
|---|---|
| `Image.r95-afdo-r2b-noacomp` | `04ab0fd57fcb753284921f94147bdcf0811e6ad6781cc6c2373400c4a77eef1e` |
| `Image.r95-nonafdo-r2b-noacomp` | `60016767b92555bf954b3805aca694f4abfea508dfa038aa2ef892abaacb541f` |
| `boot-pulse2-r95-afdo-r2b-noacomp-8p-full.img` | `d06be80d58e7fc6d2d9c1b6c2143055039af56f96547811098fe7cc70d1a7a90` |
| `boot-pulse2-r95-afdo-r2b-noacomp-8p-small.img` | `65e38df3b0b677886eaf990bf2c5580a61308812cee45059ea90acc3f3d15c6a` |
| `boot-pulse2-r95-nonafdo-r2b-noacomp-8p-full.img` | `3e6c6988b32eef5954b929bf30a3e7c88776c6545313f12d001de49e8205fd15` |
| `boot-pulse2-r95-nonafdo-r2b-noacomp-8p-small.img` | `b4a65cbe937245434707f736b0fdcf316aaaa0b4b8a211964f76b426bf9e39a1` |
| `config.r95-afdo-r2b-noacomp` | `53a9cc4a55fa04d1a8448ac8935f5d314006c70cd5e007159eee3d9098ed84d0` |
| `config.r95-nonafdo-r2b-noacomp` | `c5592c4e15add82540bb05ae186f33b2060a2d7aa94dac0c74eeeb4362fc4d95` |
| `vmlinux.symvers-r95-afdo-r2b-noacomp` | `c103c470fb6232a37e3413085c8e8e74d738cb77259dd2f27a1beed8c7a0f6c0` |
| `vmlinux.symvers-r95-nonafdo-r2b-noacomp` | `c103c470fb6232a37e3413085c8e8e74d738cb77259dd2f27a1beed8c7a0f6c0` |

## 配置和符号

- 两版配置只有 `CONFIG_AUTOFDO_CLANG` 不同。
- 两版 `vmlinux.symvers` 均为 15,610 行，哈希完全一致。
- 两个 Image 的 `uname -r` 均保持 `6.1.157-android14-11-o-gdb34703cc893`。
- 两个完整 boot 都包含 `memcomp.sync_batch_pages=8`。
- `memcomp_deferred` 在 R2-B 中为 208 B。
- 源码中 Memcomp 不再直接 `select CRYPTO_ACOMP2`；最终配置仍可能由 `CRYPTO_MANAGER2` 保留该子系统。

## 架构简化

- 软件 workqueue 异步池、异步请求、异步 KUnit 和不可达硬件 acomp 池已删除。
- `async_enabled` 读回 `unavailable`，`async_proactive` 为 0，`exec_mode=async` 返回 `EOPNOTSUPP`。
- 保留逐页同步、同步批量、共享 reclaim context、ctxfix、partial/tail flush、失败回滚和 PGSTEAL 补记。
- 默认 `exec_mode=page`；只有手动设置 `exec_mode=batch` 才进入 8 页同步批量。

## QEMU 功能回归

### AFDO no-acomp Image

此前 R2-B 验证使用同一 `Image.r95-afdo-r2b-noacomp`：page、batch、partial 和 8 页 batch 均完成回读；8 页组为 304 批 / 2,432 页，`pgsteal` 2,432，无 panic、Oops、CFI failure 或真实 swap。

### 非 AFDO Image

4 vCPU、40 MiB 工作集、8 MiB 请求，`memcomp.sync_batch_pages=8`：

```text
THR EXEC_MODE batch
THR RESULT pgsteal_delta=2432 pswpout_delta=0 worker_pages_delta=0
THR VERIFY bytes=41943040
THR INTEGRITY PASS
sync_batch: batches 304, pages 2432
```

QEMU 只证明功能、配置和完整性，不能当作真机性能数据。

## 真机 AFDO 验证

- 设备：RMX3888，ColorOS 17 `RMX3888_17.0.0.120(CN01)`；活动槽 `_a`。
- 已刷入 `boot_a`，boot SHA-256 为 `d06be80d58e7fc6d2d9c1b6c2143055039af56f96547811098fe7cc70d1a7a90`。
- `uname -v` 为 `#95-afdo-r2b-noacomp SMP PREEMPT Sat Dec 12 21:16:42 CST 2026`。
- cmdline 包含 `memcomp.sync_batch_pages=8`。
- cpu0-7 的 scaling min/max 均达到对应 cpuinfo max。
- Addon 1.9.4：`backend=kernel`、`execution=batch`、`compression=batch`、`owner=kernel`。

### 1 GiB，三对交替，整页校验

| 轮次 | 模式 | 回收时间 | requester CPU | pgsteal | 批次计数 | 完整性 |
|---|---|---:|---:|---:|---:|---:|
| 13 | page | 983.048 ms | 979.030 ms | 255296 | 0 | PASS |
| 14 | batch | 917.496 ms | 913.554 ms | 255296 | 31912 批 / 255296 页 | PASS |
| 15 | batch | 927.636 ms | 923.782 ms | 255296 | 31912 批 / 255296 页 | PASS |
| 16 | page | 950.385 ms | 946.438 ms | 255296 | 0 | PASS |
| 17 | page | 984.940 ms | 980.920 ms | 255296 | 0 | PASS |
| 18 | batch | 935.650 ms | 931.826 ms | 255296 | 31912 批 / 255296 页 | PASS |

page 均值 972.79 ms，batch 均值 926.93 ms；batch 回收时间低约 4.7%，requester CPU 低约 4.7%。六轮 `pswpout_delta=0`，page 轮 `sync_batch` 增量为 0，batch 轮批次计数与 `pgsteal` 对齐。

### 32 页参考

频率已调整好的条件下，旧 32 页参考轮为 page 199.886 ms、batch 168.119 ms。该轮使用 256 MiB 数据集和首字节校验，本轮使用 1 GiB 和整页校验，不能直接换算成固定退化幅度，只保留为方向参考。

## Addon 1.9.4

- ZIP：`Pulse-Kernel-Addon-v1.9.4.zip`
- SHA-256：`4e6d936f7253b01843fa7c0bac8e382c652b37f3f012a2876bfebdb4818838fd`
- 1.9.4 适配 R2-B：`async_enabled=unavailable` 时 WebUI 隐藏 async 按钮并显示“后台异步（已移除）”，`control.sh set-mode async` 直接返回不支持。
- 手机验证：`set-mode async` 输出 `async execution removed in this kernel`，exit 2，配置保持 batch；`set-mode sync` 切到 page；`set-mode batch` 切回 batch。
- `pulse-reclaim` daemon 不存在；backend=kernel 下没有常驻扫描进程。

## 未完成验证

- 非 AFDO 版未刷入真机。
- 未做前台帧时间、功耗、温升和长期保活专项。
- 未做高存储压力、混合执行域长稳和 memcg 长稳并发。
