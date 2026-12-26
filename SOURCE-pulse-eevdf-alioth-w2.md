# Pulse EEVDF · Alioth W2 源码与构建说明

本说明对应真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17 `.120`）的 `pulse-eevdf-alioth-w2` 实验预发布。对应源码、厂商源码、配置、符号表、补丁与文档位于 Release 的 `source-pulse-eevdf-alioth-w2.tar.gz`。

## 来源与修改

- EEVDF 调度核心来自 [shore0227/Alioth_Kernel](https://github.com/shore0227/Alioth_Kernel) 的 `android14-6.1.141-oki` 开源内核。本版将相关调度实现移植到 Pulse 的 Linux 6.1.157 / SM8650 基线，并完成调度类、实体字段、rbtree augmented 接口、分组调度配置及 OPlus 厂商代码适配。
- 本项目的增量修改为 W2 有界唤醒 lag。`W2-bounded-wakeup-lag.patch` 记录相对 Alioth EEVDF 移植基线的增量，完整变更以归档内源码树为准。
- `CONFIG_SCHED_CLASS_EXT` 未设置；本版不包含启用的 SCX 调度类。
- 构建保留 Pulse Memcomp 与 OPlus 兼容修复。
- 显示路径保留内核层自动亮度同值去重，位于 `kernel/common/drivers/gpu/drm/drm_mipi_dsi.c`：目标面板非零有效同亮度请求成功后 150 ms 内去重，取消背光突降拦截，不新增定时补发。

## 源码包内容

- `kernel/common/`：对应内核源码树，包含 `.scmversion`。
- `vendor/oplus/`：构建所需的 OPlus 厂商源码。
- `config.pulse-eevdf-alioth-w2`：最终配置。
- `vmlinux.symvers-pulse-eevdf-alioth-w2`：最终导出符号和 CRC。
- `W2-bounded-wakeup-lag.patch`：W2 增量补丁。
- `RELEASE/VERIFY/SOURCE` 文档、仓库 `LICENSE` 与 `NOTICE`。

源码包不包含 `out-*` 构建输出、签名私钥、设备日志、备份或内部路径。

## 构建

已验证工具链为 Android Clang 20.0.0（r547379）：

```sh
export ARCH=arm64 LLVM=1 LLVM_IAS=1
export CC=/path/to/clang-r547379/bin/clang
export HOSTCC=/path/to/clang-r547379/bin/clang
mkdir -p out
cp config.pulse-eevdf-alioth-w2 out/.config
make -C kernel/common O="$PWD/out" olddefconfig
make -C kernel/common O="$PWD/out" -j"$(nproc)" Image
```

构建元数据：

- `KBUILD_BUILD_VERSION=49`
- `KBUILD_BUILD_TIMESTAMP='Sat Dec 26 20:06:37 CST 2026'`
- `.scmversion` 为 `-gf2a142d8d978-dirty`

不同工具链安装路径、构建用户、主机名或 `KBUILD_BUILD_*` 可能改变镜像哈希。请以配置、`vmlinux.symvers`、`.scmversion` 与版本串核对源码身份。

## 实际产物

- `Image`：38,418,944 字节，SHA-256 `469dc70f8fe399c80c4bffaaf8548362f217e1f8280eeafa4f7c728499a6e724`
- `vmlinux.symvers`：15,596 项，SHA-256 `6fd3a0d2b46b7b636539168eaa8766dde95a7dea71a019fe00654744edfd5444`
- 版本串：`#49 SMP PREEMPT Sat Dec 26 20:06:37 CST 2026`
- kernel release：`6.1.157-android14-11-o-gdb34703cc893-gf2a142d8d978-dirty`

## 许可

内核与 OPlus 厂商源码沿用各文件原有许可及版权声明。Pulse 原创补丁、构建说明与文档按 GPL-2.0-only 提供。第三方名称与商标归其各自所有者。
