# Pulse2 #93 构建输入

本目录是 r93 源码快照的构建输入。主仓不存放 `kernel/common`；源码快照发布时，
把 `kernel/common`、所需 `vendor/oplus/kernel` 和符号链接放进本目录，再运行
`build.sh`。

```sh
CLANG_BIN=/path/to/clang/bin JOBS=12 bash build.sh
bash cert_gate.sh ./out-r93 ./kernel/common
```

工具链沿用 Android Clang/LLD 17.0.2，需 GNU make、binutils、flex、bison、
OpenSSL、libelf、pahole。`OUT_DIR` 与 `JOBS` 可覆盖输出位置和并行度。

## 本版补丁

- `patches/0001-zsmalloc-direct-write.patch`：zsmalloc 跨页对象直接写入，
  memcomp 两处压缩结果写入改为 `zs_obj_write()`。来源：Sergey Senozhatsky，
  `[PATCH v9 14/19] zsmalloc: introduce new object mapping API`，2025-02-27。
- 补丁针对 r93 的 `kernel/common/mm/zsmalloc.c`、`mm/memcomp.c` 和
  `include/linux/zsmalloc.h`。
- `build.sh` 会检查 `mm/zsmalloc.c` 是否已有 `zs_obj_write()`；没有则应用
  本补丁，已有则跳过。
- 补丁已通过 `git apply --check`，构建时按上面的存在性检查决定是否应用。
- `patches/0002-zsmalloc-freelist-kmap.patch`：把 `obj_malloc()` 和
  `obj_free()` 的单页短生命周期映射迁移到 `kmap_local_page()` /
  `kunmap_local()`，不改变行为。
- `patches/0003-zsmalloc-object-copy-kmap.patch`：把 `zs_object_copy()` 的
  跨页对象复制映射迁移到 `kmap_local_page()` / `kunmap_local()`，保留原有
  的逆序解除映射和页边界处理。
- `patches/0004-zsmalloc-direct-read-writeback.patch`：增加 `zs_obj_read()`，
  让 memcomp 的打包写回分支直接从 zsmalloc 对象复制到目标页，避免跨页对象
  经过 per-CPU 映射缓冲区的额外一次复制。
- `build-pgo-bolt.sh`：可选的 ThinLTO、Clang Sample PGO 和 BOLT 构建入口。
  需要外部提供 `PGO_PROFILE` 或 `BOLT_FDATA`，不会改变普通 `build.sh` 的
  默认配置。

## 说明

补丁供追溯和构建使用。如果 r93 源码快照已经包含该改动，`build.sh` 不会
重复应用。发布归档必须包含对应源码和本补丁记录。
