# Pulse2 #70 对应源码

从 [#70 预发布](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse2-r70) 下载并核对 `pulse2-r70-source.tar.gz`，在支持符号链接的 Linux 文件系统解包：

```sh
tar -xzf pulse2-r70-source.tar.gz
cd pulse2-r70
CLANG_BIN=/path/to/clang/bin bash build.sh
bash cert_gate.sh ./out-r70 ./kernel/common
```

工具链沿用 Android Clang/LLD 17.0.2，需 GNU make、binutils、flex、bison、OpenSSL、libelf、pahole。`OUT_DIR` 与 `JOBS` 可覆盖输出位置和并行度。构建工具或本地签名材料不同，重编的二进制哈希可能不同。

归档包含本版实际构建的 `kernel/common`、所需 `vendor/oplus/kernel` 及符号链接、最终配置、增量补丁、MemGuard v1.4.2 源码。补丁供追溯，已包含在归档源码内，不要重复应用。`pulse2-r70-workspace.patch` 以 #69 为起点：仅改变 Memcomp 自有 Zstd 工作区的分配方向，保留其它算法、回收策略和批次设置。KUnit 适配代码不进入发布配置。

内核基线来自 [OnePlusOSS](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635)，Memcomp 原实现来自 [nakixii/memcomp](https://github.com/nakixii/memcomp)。保留原作者署名及 GPL-2.0 许可；其他来源见仓库 README。
