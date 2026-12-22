# Pulse EEVDF Stage 6e 源码与构建说明

本说明对应 GT5 Pro（RMX3888 / SM8650 / ColorOS 17 `.120`）的 `pulse-eevdf-stage6e` 实验预发布。内核源码、厂商源码、配置、符号表、AutoFDO profile、补丁与构建脚本见 Release 的 `source-pulse-eevdf-stage6e.tar.gz`。

## 基线与源码身份

- 基线提交：`7f91bfe76aa7ffb27e09f353d238a6cbb9ab5f95`（`fix: close post-audit cleanup gaps`）。
- 本版在此基础上叠加 8 个文件的改动，完整差异见 `pulse-eevdf-stage6e.patch`（SHA-256 `04f708018b8c20d3afb7f4197ef3718adc8f91613410ab823219fad9630fc64a`）。
- 版本串：`#pulse-eevdf-stage6e SMP PREEMPT Wed Dec 23 01:55:43 CST 2026`；`uname -r` 为 `6.1.157-android14-11-o-gdb34703cc893`。

## 8 个改动文件

- `kernel/common/kernel/sched/fair.c`：Pulse EEVDF 调度实现（虚拟 deadline、augmented rb-tree 最小 vruntime、饱和运算、切片/debugfs/参数与 Stage 6e 修复）。
- `kernel/common/kernel/sched/features.h`：`SCHED_FEAT(HRTICK, true)`。
- `kernel/common/kernel/sched/core.c`：`pulse_weighted_time` / `pulse_deadline` 初始化与 `ENQUEUE_INITIAL`。
- `kernel/common/kernel/sched/debug.c`：debugfs `base_slice_ns`。
- `kernel/common/include/linux/sched.h`：`sched_entity` 的 KABI reserve 1/2/4 复用为 `pulse_deadline` / `pulse_min_vruntime` / `pulse_weighted_time`。
- `kernel/common/kernel/sched/sched.h`：`cfs_rq.pulse_load` / `pulse_sum`、`ENQUEUE_INITIAL` 与 debugfs 原型。
- `kernel/common/fs/f2fs/gc.c`：后台 GC nice=19，前台/紧急 GC 临时恢复 nice=0。
- `kernel/common/mm/zsmalloc.c`：zsmalloc 实验 A，空 zspage 释放移出 `pool->lock`。

## 配置

- `config.pulse-eevdf-stage6e-afdo`：ThinLTO + AutoFDO，SHA-256 `8fa8f07ef1a99d9205641905ed0ea18a45670ecd7027a15176da9c8c1a80ca4c`。
- 关键值：`CONFIG_LOCALVERSION="-android14-11-o-gdb34703cc893"`、`CONFIG_LTO_CLANG_THIN=y`、`CONFIG_AUTOFDO_CLANG=y`、`CONFIG_HZ=250`、`CONFIG_SCHED_CLASS_EXT=y`、`CONFIG_SCHED_DEBUG=y`、`CONFIG_DEBUG_LIST=y`、`CONFIG_KASAN=y`、`CONFIG_KFENCE=y`、`CONFIG_UBSAN` 未设置、`CONFIG_MEMCOMP=y`、`CONFIG_MEMCOMP_DEBUG_STATS=y`、`CONFIG_MEMCOMP_PROACTIVE_CONTROLLER=y`。
- `.scmversion` 为空文件（保留该文件），因此 `uname -r` 不带 `-dirty` 后缀。
- AutoFDO profile：`kernel-93-final.afdo`，SHA-256 `c87462e1e288434996ae31db84f4eabaa36ea561cfecc0be085e11db9759ea31`。

## 构建

已验证工具链为 Android Clang 17.0.2（r487747c）：

```sh
TOOLCHAIN=/path/to/Clang-93/bin JOBS=6 ./build-pulse-eevdf-stage6e.sh
```

输出目录为 `out-pulse-eevdf-stage6e/`。脚本固定构建用户 `pulse`、主机 `research`、构建号 `pulse-eevdf-stage6e` 与时间戳 `Wed Dec 23 01:55:43 CST 2026`。

期望结果：

- `Image`：38,820,352 字节，SHA-256 `56ad02f46fb672f4e0276bcb661f86959791e171388486b9323904ae976eace1`
- `vmlinux.symvers`：15,639 项，SHA-256 `b4143ec09766b96023dfcf7b47f9fede4bef7bb0b7dd4cd7a39e71f5bf1c6c42`

不同工具链或宿主环境可能使二进制哈希不同；请以配置、`vmlinux.symvers` 与版本串核对。

## 验证范围

- 构建与 AutoFDO 生效、`vmlinux.symvers` 与 Stable 1215 完全一致（15,639 项）。
- QEMU（TCG）调度回归：2 vCPU / 8 vCPU 周期唤醒延迟、CFS 回退、吞吐、nice 份额与动态 renice；日志与基准源码见 `QEMU-pulse-eevdf-stage6e.tar.gz`。
- 本版尚未刷入真机验证；真机帧时间/游戏/功耗/温升/长期稳定性与厂商 DLKM 逐项运行时路径未测。

详细说明见 `RELEASE-pulse-eevdf-stage6e.md` 与 `VERIFY-pulse-eevdf-stage6e.md`。

## 许可

内核及厂商源码沿用各自原有许可；原创补丁、构建脚本与文档按 GPL-2.0-only 提供。第三方名称与商标归其各自所有者。
