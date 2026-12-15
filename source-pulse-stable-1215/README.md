# Pulse Stable 1215 构建输入

本目录对应 GT5 Pro（RMX3888 / SM8650 / ColorOS 17 `.120`）的 `pulse-stable-1215` 构建输入。这是第一个以精简 Memcomp 架构为基础、并对照原厂内核补齐回收/KMI 兼容导出的稳定版本。完整源码、厂商源码、配置、符号表、AutoFDO profile、构建脚本与关键补丁见 Release 的 `source-pulse-stable-1215.tar.gz`。

## 基线

- 功能基线：Pulse2 R2-B no-acomp 同步执行树。
- 默认执行方式：逐页同步。
- 可选执行方式：8 页同步批量；发布 boot 通过 `memcomp.sync_batch_pages=8` 指定批次上限，仍需手动切换 `exec_mode=batch`。
- 软件 workqueue 异步和不可达硬件 acomp 池已删除。

## 本版兼容补丁

- 恢复原厂 `struct scan_control` 的 128 B 布局，`android_vendor_data1` 回到偏移 120。
- 恢复 9 个 MGLRU/回收 tracepoint/traceiter：`kswapd_shrink_node`、`perform_reclaim`、`clear_reclaimed_folio`、`evict_folios_bypass`、`filemap_pages`、`keep_reclaimed_folio`、`lru_gen_add_folio_skip`、`lru_gen_del_folio_skip`、`mglru_should_abort_scan_ex`。
- 导出 `isolate_folio`，CRC `0xc25ee4e8`。
- 补充 `ufshcd_dealloc_host` 兼容导出，CRC `0xf2ef8538`。
- 保留 ThinLTO、AutoFDO、CFI、SCS 和既有 Memcomp 修复；PGO/BOLT 仅保留历史构建脚本，不是本版交付能力。

完整相对基线差异见 `pulse-stable-1215-from-r2b.patch`；回收兼容补丁另见 `r2c-restore-reclaim.patch`。

## 配置

- `config.pulse-stable-1215-afdo`：ThinLTO + AutoFDO。
- `config.pulse-stable-1215-thinlto`：同一配置，仅关闭 `CONFIG_AUTOFDO_CLANG`。

两版 `vmlinux.symvers` 应完全一致。AutoFDO 使用 `kernel-r95-douyin-lowweight.afdo`。

## 构建

已验证工具链为 Android Clang 17.0.2：

```sh
TOOLCHAIN=/path/to/Clang-93/bin JOBS=12 ./build-pulse-stable-1215.sh
```

脚本会分别生成 `out-pulse-stable-1215-afdo` 和 `out-pulse-stable-1215-thinlto`。构建版本串应为：

```text
#95-pulse-stable-1215 SMP PREEMPT Tue Dec 15 21:30:00 CST 2026
```

`uname -r` 必须保持：

```text
6.1.157-android14-11-o-gdb34703cc893
```

## 验证范围

QEMU 已覆盖逐页、8 页批量、尾批、32 页批量（仅回归项，不是交付上限）、page/batch 双向切换和 ThinLTO 冒烟。490 项静态模块门禁通过的口径是：488 个常规厂商模块加同树 `rfkill.ko`、`libarc4.ko`；不代表整机所有模块都已逐一验证。

详细结果见 Release 的 `VERIFY-pulse-stable-1215.md`。
