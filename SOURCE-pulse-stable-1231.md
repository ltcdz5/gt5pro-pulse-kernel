# Pulse Stable 1231 源码、来源与重建

对应 Linux 6.1.157、构建号 #65、ColorOS 17 `RMX3888_17.0.0.120(CN01)`。Pulse Kernel 由 **ltcdz5** 维护，项目地址：https://github.com/ltcdz5/gt5pro-pulse-kernel 。

## 来源、署名与许可

- **调度**：EEVDF、sched_ext、BPF、game_opt 的相关实现来自 [shore0227/Alioth_Kernel](https://github.com/shore0227/Alioth_Kernel)。参考快照与 OnePlusOSS 分支、提交记录见源码包内 `kernel/ATTRIBUTION.md`。Pulse 的适配、修复和精简署名 ltcdz5；原文件版权、SPDX 和许可证均保留。
- **Module overlay**：基于 [brokestar233/android_kernel_common_oneplus_sm8650](https://github.com/brokestar233/android_kernel_common_oneplus_sm8650) 的 Module overlay（提交见源码头注释）。Pulse 加入字典差分、原件及还原结果校验、失败清理和加载流程接入。
- **WALT**：厂商实现来源于 realme GT5 Pro Android B 内核与 vendor 开源，具体提交及 Pulse 修改边界见源码包内 `walt/ATTRIBUTION.md`。高通、Linux Foundation 等原有版权保留。源码包不含从手机提取的原厂 `.ko`。
- **Memcomp**：来源为 [nakixii/memcomp](https://github.com/nakixii/memcomp) 及 Pulse 原有实现。zsmalloc 与回收路径的其他上游署名保留在相应文件和 `kernel/ATTRIBUTION.md`。
- **平台及其他上游**：OnePlusOSS、realme、Android Common Kernel、Linux、sched_ext、KernelSU 等。各文件按其 SPDX 或附带许可证分发；Pulse 自有代码为 GPL-2.0-only。Addon 的字体为 SIL OFL 1.1，glibc/GCC 运行库及 AnyKernel3、BusyBox 的许可随相关文件提供。

若发现遗漏或署名有误，请通过 GitHub Issue 联系补充。第三方作者和项目未为本版本背书。

## 源码包内容

`source-pulse-stable-1231.tar.gz` 包含：

- `kernel/`：可构建的内核与厂商源码、`build-image.sh`、`verify-image-65.py`、最终配置、符号总表及 `ATTRIBUTION.md`。公开源码额外加入了 Pulse 署名注释；没有改变 #65 镜像的执行逻辑。
- `walt/`：优化后的 `sched-walt` 源码、厂商参考树、`build-walt.sh`、`ATTRIBUTION.md`、`config.walt`、`vmlinux.symvers.walt` 及用于模块链接的 `peer.symvers`。已排除实验副本、本机构建路径和生成对象。
- `addon/`：Pulse Kernel Addon 1.9.11 源码、WebUI、测试、构建与打包脚本、许可证和 `NOTICE`。不包含编译产物目录。

## 重建

内核使用 Android Clang **20.0.0 r547379**、ThinLTO、全局 O2；不启用 AutoFDO、Neoverse V2 调优或局部 O3。需要 GNU make、flex、bison、OpenSSL、libelf、pahole、Python 3、ccache 及相应工具链，按 `kernel/build-image.sh` 设置 `PULSE_LLVM_BIN`、`PULSE_CCACHE`、`PULSE_JOBS`。脚本固定构建用户名、主机标识和 #65 时间戳，不生成签名密钥，最后用 `verify-image-65.py` 对照已交付 Image 的哈希。不同工具链、头文件或构建路径可能造成字节差异。

WALT 模块使用 `walt/build-walt.sh FRESH_OUTPUT_DIR` 重建，沿用已记录的编译参数（包含兼容性探测、边界检查插桩和 `-mtune=cortex-a720`）与 `config.walt`、`peer.symvers`。脚本不签名、不加载模块。发布镜像使用原 BTF 打包流程将模块附加到最终的 runtime base BTF 后去掉调试信息；此过程不改变已分配的运行段与重定位。独立源码树和构建路径可能改变调试段或最终哈希，不能用哈希差异推断代码不同。原厂 `.120` 模块不公开分发，不能由源码包重构其完整原件。

Addon 在 Linux ARM64 交叉环境使用 `aarch64-linux-gnu-gcc`、静态链接和宿主 `gcc`，运行 `bash package.sh`。WebUI 测试位于 `addon/tests/`，需要 Node.js 与 Playwright/Chromium；测试不访问手机。重新打包 ZIP 的哈希可能与固定时间戳之外的压缩库实现差异有关，功能文件应与同版本源码一致。

完整 boot 是独立封装的产物，不由 `build-image.sh` 直接生成。请保留自己的原厂或已知可用完整 boot 备份用于回退；不要将裸 Image 直接刷入任何分区。
