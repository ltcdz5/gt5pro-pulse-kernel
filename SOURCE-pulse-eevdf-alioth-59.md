# Pulse EEVDF · Alioth #59 源码与构建

下载本次 Release 的 source-pulse-eevdf-alioth-59.tar.gz。GitHub 自动生成的 Source code 只对应发布仓库。请在区分大小写、支持符号链接的 Linux 文件系统解包，保留 kernel/common/.scmversion、vendor/oplus 和相对链接。

## 来源与致谢

特别感谢 [shore0227/Alioth_Kernel](https://github.com/shore0227/Alioth_Kernel) 开放 android14-6.1.141-oki 的 EEVDF、sched_ext、BPF 与 OPlus 适配实现。参照 [ltcdz5/Alioth_Kernel](https://github.com/ltcdz5/Alioth_Kernel) 快照 `a5a0979d8c7a3279a93644a6dc4858eea3da82e7f4b83141604ec71baa4f0a42`（Git SHA-256）。Alioth 标注的 OnePlusOSS SM8650 参考分支为 oneplus/sm8650_b_16.0.0_ace_3_pro，提交 5c8c927af4bd98f35e4d0bfd5a2d1fdba30f3b56。沿用原文件版权，感谢 Meta、Tejun Heo、David Vernet 与 Linux 调度社区。空闲均衡参考 Linux stable 51e1b67a5eb6。以上项目未为本版背书。

- Pulse 基线来自 [OnePlusOSS SM8635](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635)。设备适配参考 [cctv18 PR 85](https://github.com/cctv18/oppo_oplus_realme_sm8650/pull/85)。
- Memcomp 来自 [nakixii/memcomp](https://github.com/nakixii/memcomp)，zsmalloc 直接写入参考 [Sergey Senozhatsky](https://lists.openwall.net/linux-kernel/2025/02/27/414)。感谢 ferstar/kernel_manifest、helloklf 的 Scene Swap Controller、OnePlusOSS hybridswapd、ACLaniakea/coloros-pad-fixes 和 KernelSU。详见模块 README。
- Pulse 原创部分按 GPL-2.0-only 提供。内核修改沿用对应文件许可，含 GPL-2.0+、Linux-syscall-note、双许可及显示代码的 MIT 风格条款，详见文件头、COPYING 和 LICENSES。模块字体 Inter、Source Han Sans SC VF、Noto Sans SC Thin 按 SIL OFL 1.1 分发，见模块 NOTICE 和字体许可。
- [osm0sis/AnyKernel3](https://github.com/osm0sis/AnyKernel3) 沿用原脚本三条款许可，BusyBox 为 GPLv2。模块静态链接 glibc 2.39（主体 LGPL-2.1-or-later）及 GCC 运行库（GPLv3 附运行库例外），重链方法和附加许可见模块 README、NOTICE。其余工具按各自上游许可。厂商运行时模块、原厂决策 XML、服务 JAR 和签名私钥均不随对应源码提供。

## 变更核对

CHANGES.tsv 逐项列出 W2 和本版 kernel、vendor 的 SHA-256。W2-to-59.patch 在 W2 完整源码根目录用 `patch -p1 --fuzz=0 < W2-to-59.patch` 应用。另从新归档复制 kernel/common/certs/pulse-module-public.pem 至 kernel/common/certs，排除旧 kernel/common/tools/testing/selftests/sgx/sign_key.pem 测试材料。配置、符号表和 Addon 另附。ALIOTH.tsv 以 kernel/common 为根，对照 69 项，其中 56 项相同，game_opt 的 22 项全部相同。这个数字只适用于清单范围。

## 构建

用 Android Clang r487747c、LLVM、LLD 17.0.2、GNU make、flex、bison、OpenSSL、libelf、pahole、Python 3。将工具链 bin 加入 PATH，在源码包根目录执行 `JOBS=8 bash build-image.sh`。脚本只构建 Image 并核对内嵌证书，使用现有公开证书。请用全新输出目录。不同工具版本、路径和构建环境可能影响字节结果。模块的 Makefile、package.sh 与 src 在 addon-v1.9.9 内，使用该目录 README 的方法构建。完整 boot 还需相同机型与固件的匹配模板，不能直接将裸 Image 写入 boot。
