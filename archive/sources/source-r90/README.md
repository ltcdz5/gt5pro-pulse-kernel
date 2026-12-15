# Pulse2 #90 对应源码

从 [#90 预发布](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse2-r90) 下载并核对 `pulse2-r90-source.tar.gz`，在支持符号链接的 Linux 文件系统解包：

```sh
tar -xzf pulse2-r90-source.tar.gz
cd pulse2-r90
CLANG_BIN=/path/to/clang/bin bash build.sh
bash cert_gate.sh ./out-r90 ./kernel/common
```

工具链沿用 Android Clang/LLD 17.0.2，需 GNU make、binutils、flex、bison、OpenSSL、libelf、pahole。`OUT_DIR` 与 `JOBS` 可覆盖输出位置和并行度。发布镜像构建时没有固定 `KBUILD_BUILD_TIMESTAMP`，重编的时间戳、Build ID 和哈希会与附件不同。

归档包含本版实际构建的 `kernel/common`、所需 `vendor/oplus/kernel` 及符号链接、最终配置、增量补丁、MemGuard v1.5.0 源码。

- `patches/pulse2-r90-vs-r73.patch`：以 #73 发布源码为起点的累计生产代码差异（`mm/vmscan.c`、`mm/memcomp.c`、`include/linux/memcomp.h`、`mm/memcomp/{storage,resident}.h`、`mm/internal.h`、`mm/filemap.c`）。
- `patches/drop-folio-wait.patch`：本轮缺页等待期 folio 引用的最小修复。

补丁供追溯，已包含在归档源码内，不要重复应用。KUnit 测试文件（`mm/memcomp/tests/`）留在树内但不进入发布配置：`config.pulse2-r90` 未开启 `CONFIG_MEMCOMP_KUNIT_TEST`。

内核基线来自 [OnePlusOSS](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635)，Memcomp 原实现来自 [nakixii/memcomp](https://github.com/nakixii/memcomp)。保留原作者署名及 GPL-2.0 许可；其他来源见仓库 README。
