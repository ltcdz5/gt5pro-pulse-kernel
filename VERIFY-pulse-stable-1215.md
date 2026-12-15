# Pulse Stable 1215 验证记录

日期：2026-12-15

## 构建身份

| 项目 | 值 |
|---|---|
| 版本串 | `#95-pulse-stable-1215 SMP PREEMPT Tue Dec 15 21:30:00 CST 2026` |
| AFDO Image | `43a97b6814a464e37cdfbb068a4fbf0f05932e1e412430ccb0f8629252a3f1c3` |
| ThinLTO Image | `9a6359b809e5c46b73ba93c339175df78bad2a5285ee07d8e51c4ca6470b07d0` |
| AFDO 配置 | `53a9cc4a55fa04d1a8448ac8935f5d314006c70cd5e007159eee3d9098ed84d0` |
| ThinLTO 配置 | `c5592c4e15add82540bb05ae186f33b2060a2d7aa94dac0c74eeeb4362fc4d95` |
| 两版 `vmlinux.symvers` | `b4143ec09766b96023dfcf7b47f9fede4bef7bb0b7dd4cd7a39e71f5bf1c6c42` |

两版配置只有 `CONFIG_AUTOFDO_CLANG` 不同；`vmlinux.symvers` 都是 15,639 行且逐字节一致。

## KMI 与结构布局

- `sizeof(struct scan_control) = 128`，`android_vendor_data1` 偏移 120。
- `sizeof(struct memcomp_deferred) = 208`。
- R2-B 基线 15,610 项导出没有丢失或 CRC 变化。
- `isolate_folio` CRC `0xc25ee4e8`，`ufshcd_dealloc_host` CRC `0xf2ef8538`，均与原厂一致。
- 本版按原厂 BTF 和调用点补齐本稳定版实际需要的回收/KMI 兼容导出，没有使用 CRC 覆写、空实现占位或强制加载。

## QEMU 回归

AutoFDO：

| 场景 | 证据 |
|---|---|
| 逐页 | `pgsteal_delta=2432`，`pending=0 owner=0`，INTEGRITY PASS |
| 8 页批量 | 304 批 / 2432 页，INTEGRITY PASS |
| 尾批 | 312 批 / 2490 页，INTEGRITY PASS |
| 32 页批量（仅 QEMU 回归，不是交付上限） | 76 批 / 2432 页，INTEGRITY PASS |
| page→batch | 288 批 / 2304 页，`pending=0 owner=0 lease_ok=1`，INTEGRITY PASS |
| batch→page | 304 批 / 2432 页，`pending=0 owner=0 lease_ok=1`，INTEGRITY PASS |

ThinLTO：

- 逐页：`pgsteal_delta=2432`，INTEGRITY PASS。
- 8 页批量：304 批 / 2432 页，INTEGRITY PASS。

全部 QEMU 日志位于 `QEMU-pulse-stable-1215.tar.gz`。未发现 panic、Oops、CFI failure、BUG 或 CPU warning。

## 模块门禁

`gate_all_modules.py --no-extra`：

```text
解析成功 490 个模块；有问题 = 0 个（缺失>0 或 CRC不符>0）
VERDICT: PASS modules=490 missing=0 crc=0
```

这 490 项是本次检查的样本：488 个常规厂商模块加当前源码树构建的 `rfkill.ko`、`libarc4.ko`，不代表整机所有模块都已逐一验证。

## Boot 与附件

- 完整 boot 保留基线 cmdline 的 `memcomp.sync_batch_pages=8`，无 ramdisk。
- 新内核载荷位于 4096 偏移，AVBf 结构存在并指向 AVB0；这不等同于原厂 AVB 签名认证。
- 精简 boot 是完整 boot 的前缀裁剪，内核载荷和 cmdline 一致。
- AK3 包内 `pulse2-boot.img` 的 SHA-256 与对应完整 boot 一致，`anykernel.sh` 的 `expected` 已同步更新。

## 稳定性结论

- 构建身份、双版本配置差异、符号表一致性、结构布局和启动载荷均已核对。
- 两版均通过对应的 QEMU 逐页/批量及切换回归，回读完整，无 panic、Oops、CFI failure 或资源泄漏迹象。
- 本次发布的 490 项静态模块样本（488 个常规厂商模块 + 同树 `rfkill.ko`、`libarc4.ko`）依赖与 CRC 门禁全部通过，不代表整机所有模块都已逐一验证。
- 基于以上门禁，本版理论上可稳定日用，定位为 Pulse Stable 1215 基线版本。
- AVB 元数据沿用底包，保留结构完整性；该项只描述镜像结构，不代表原厂签名认证。
