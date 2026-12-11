# Pulse2 #95 8 页批量同步构建输入

本目录是 8 页同步批量实验版的构建输入。完整源码、厂商源码、配置、符号表、AutoFDO profile 和补丁见 Release 的 `pulse2-r95-batch8-source.tar.gz`。

## 构建组合

- 功能基线：Pulse2 #95，保留 zsmalloc 直接写入和既有 Memcomp 修复。
- 新增：同步批量路径复用单个 reclaim context，先 unmap 一批页，再统一压缩和 store。
- 批量深度：本版 boot 固定传入 `memcomp.sync_batch_pages=8`。
- 默认：`exec_mode=page`。软件异步默认关闭，已准备放弃，仅保留兼容实验入口。

## 配置

- `config.pulse2-r95-batch8-afdo`：ThinLTO + AutoFDO。
- `config.pulse2-r95-batch8-nonafdo`：同一配置，仅关闭 `CONFIG_AUTOFDO_CLANG`。

两版 `vmlinux.symvers` 应一致。

## 构建

```sh
CLANG_BIN=/path/to/android-clang-17.0.2/bin \
JOBS=12 \
bash build.sh afdo ./kernel/common ./out-batch8-afdo "$CLANG_BIN" \
  ./config.pulse2-r95-batch8-afdo ./kernel-r95-douyin-lowweight.afdo
```

```sh
CLANG_BIN=/path/to/android-clang-17.0.2/bin \
JOBS=12 \
bash build.sh thinlto ./kernel/common ./out-batch8-nonafdo "$CLANG_BIN" \
  ./config.pulse2-r95-batch8-nonafdo
```

## 补丁

`patches/sync-batch-8.patch` 是从生产 R6 树到本版 `mm/memcomp.c`、`mm/vmscan.c` 和 `include/linux/memcomp.h` 的增量，包含同步批量、批量深度参数、联合体布局和生命周期修复。完整源码快照已经包含补丁效果。
