# Pulse2 #95 构建输入

本目录是 Pulse2 #95 的双构建输入说明。完整内核源码、OnePlusOSS 厂商源码、最终配置和符号表见 Release 的 `pulse2-r95-source.tar.gz`；本目录只保留可审阅的构建入口和补丁记录。

## 组合

- 基线：Pulse2 #91 已验收的 Memcomp、异步回收、主动回收。
- 保留：`#92` zsmalloc `zs_obj_write()` 直接写入。
- 不采用：`#93` 的 freelist/object-copy kmap 迁移；独立验证没有稳定性能收益。
- 两种发布构建：ThinLTO，以及 ThinLTO + AutoFDO；功能源码和配置相同，只允许 LTO/AutoFDO 差异。

## 配置

- `config.pulse2-r95-thinlto`：`CONFIG_LTO_CLANG_THIN=y`，关闭 AutoFDO。
- `config.pulse2-r95-afdo`：同一配置加上 `CONFIG_AUTOFDO_CLANG=y`。

## 构建

把完整源码快照放到本目录的 `kernel/common`，然后执行：

```sh
CLANG_BIN=/path/to/android-clang-17.0.2/bin \
JOBS=12 \
bash build.sh thinlto ./kernel/common ./out-r95-thinlto "$CLANG_BIN" \
  ./config.pulse2-r95-thinlto
```

AutoFDO 构建追加 profile 路径：

```sh
CLANG_BIN=/path/to/android-clang-17.0.2/bin \
JOBS=12 \
bash build.sh afdo ./kernel/common ./out-r95-afdo "$CLANG_BIN" \
  ./config.pulse2-r95-thinlto ./kernel-93-final.afdo
```

Profile、采样权重和匹配边界见源码包内的 `SAMPLING.md`。Profile 来自 #93 真机采样树，包含已撤回的 kmap，属于近似匹配；不要把它描述为严格同源码 profile。

## 补丁记录

`patches/0001-zsmalloc-direct-write.patch` 是 #92 的直接写入补丁，完整源码快照已经包含其效果；保留补丁用于审阅和回退。`0002`/`0003` kmap 补丁不随本版发布，也不应应用到生产树。

## 验收

完整验收记录见 [../../../docs/verification/VERIFY-pulse2-r95.md](../../../docs/verification/VERIFY-pulse2-r95.md)，发布说明见 [../../../docs/releases/RELEASE-pulse2-r95.md](../../../docs/releases/RELEASE-pulse2-r95.md)。

## 致谢

[ferstar](https://github.com/ferstar/kernel_manifest) 的 kernel_manifest 项目提供 PAGEOUT/COLD 修复与 Memcomp 监控数据项参考（GPL-2.0）。
