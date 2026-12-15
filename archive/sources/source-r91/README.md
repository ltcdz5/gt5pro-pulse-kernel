# Pulse2 #91 对应源码

从 [#91 预发布](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse2-r91) 下载并核对 `pulse2-r91-source.tar.gz`，在支持符号链接的 Linux 文件系统解包：

```sh
tar -xzf pulse2-r91-source.tar.gz
cd pulse2-r91
CLANG_BIN=/path/to/clang/bin bash build.sh
bash cert_gate.sh ./out-r91 ./kernel/common
```

工具链沿用 Android Clang/LLD 17.0.2，需 GNU make、binutils、flex、bison、OpenSSL、libelf、pahole。`OUT_DIR` 与 `JOBS` 可覆盖输出位置和并行度。发布镜像构建时没有固定 `KBUILD_BUILD_TIMESTAMP`，重编的时间戳、Build ID 和哈希会与附件不同。

归档包含本版实际构建的 `kernel/common`、所需 `vendor/oplus/kernel` 及符号链接、最终配置、累计补丁和 Pulse Kernel Addon v1.7.0 源码。

- `patches/pulse2-r91-vs-r90.patch`：以 #90 发布源码为起点的累计生产代码差异（`mm/vmscan.c`、`mm/memcomp.c`、`include/linux/memcomp.h`）。
- 补丁供追溯，已包含在归档源码内，不要重复应用。

## AK3 安装器源码

- `ak3/anykernel.sh`：安装脚本模板。
- `ak3/package.py`：打包器，`--firmware-120-91` 会注入 #91 的完整 boot 镜像 SHA-256 和版本文字。
- `ak3/README.md`：包内说明模板。
- `ak3/verify_relaxed_ak3.py`：放宽校验后的静态验证脚本。

重新打包示例：

```sh
python3 source-r91/ak3/package.py <AnyKernel3 源树或旧 AK3 zip> \
  boot-pulse2-r91-full.img <输出 zip> --firmware-120-91
python3 source-r91/ak3/verify_relaxed_ak3.py <输出 zip>
```

内核基线来自 [OnePlusOSS](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635)，Memcomp 原实现来自 [nakixii/memcomp](https://github.com/nakixii/memcomp)。保留原作者署名及 GPL-2.0 许可；其他来源见仓库 README。
