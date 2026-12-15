# Pulse2 R6 主动回收实验版验证记录

日期：2026-12-08。状态：AFDO 版已真机刷入并启动验证；非 AFDO 版完成离线构建与 QEMU 验证。

## 版本与产物

| 项目 | AFDO | Non-AFDO |
|---|---|---|
| 构建标识 | `#95-afdo-proactive-r6-test` | `#95-nonafdo-proactive-r6-test` |
| Image | `Image.r95-afdo-proactive-r6` 38,820,352 B | `Image.r95-nonafdo-proactive-r6` 38,554,112 B |
| Image SHA-256 | `4b230d7deac44c88469d64e41358e811bf829a8fa0967d8f9aa4343b37a99fe2` | `e6e3938a4fa1ebbcba2b90b229f0cb5d515627bffa603532c87cdbf3704fa81f` |
| 完整 boot | `boot-pulse2-r95-afdo-proactive-r6-full.img` | `boot-pulse2-r95-nonafdo-proactive-r6-full.img` |
| 完整 boot SHA-256 | `c72c3964312d9bfff5309a4ee189b27571ed44a3bba4d0829c23386109ca2ea3` | `22b0493acd80fc36c624c9f4e4de31e4708cccbfb20f3f1cf07f636fb333b4db` |
| AK3 SHA-256 | `6395f4ee918e9f3fe74454ccd3932f264064b1f5e61a88118b753256c9c9e53f` | `17ad22371bab70cedacdfaac07fe9d064a03be4a08d491913dffdaa1426335c1` |
| 配置 SHA-256 | `53a9cc4a55fa04d1a8448ac8935f5d314006c70cd5e007159eee3d9098ed84d0` | `c5592c4e15add82540bb05ae186f33b2060a2d7aa94dac0c74eeeb4362fc4d95` |
| symvers SHA-256 | `c103c470fb6232a37e3413085c8e8e74d738cb77259dd2f27a1beed8c7a0f6c0` | 同左 |

源码归档：`pulse2-r95-proactive-r6-source.tar.gz`，含 R95+R6 源码、`native-final-r95.patch`、两份构建脚本、配置、profile 和说明。

## 配置与编译

- AFDO 与 Non-AFDO 的 `.config` 逐行比较只有 `CONFIG_AUTOFDO_CLANG=y` 与 `# CONFIG_AUTOFDO_CLANG is not set` 两项；两版均 `CONFIG_LTO_CLANG_THIN=y`、`CONFIG_CFI_CLANG=y`、`CONFIG_MEMCOMP_PROACTIVE_CONTROLLER=y`。
- 编译器为 Clang 17.0.2（Android LLVM 10087095，r487747c）。
- AFDO 的 `mm/.memcomp.o.cmd`、`mm/.memcontrol.o.cmd`、`mm/.vmscan.o.cmd` 含 `-flto=thin` 和 `-fprofile-sample-use=<profile>`；链接命令含 `--lto-sample-profile=<profile>`。
- nVHE `Makefile.nvhe` 保持 `AUTOFDO_PROFILE := n`，无 `llvm.call-graph-profile` 重定位。
- 两版 symvers 排序后与 R95 完全相同，均 15,610 行。

## Boot / AK3

- 两份完整 boot 均为 201,326,592 B；Boot v4 header、内核载荷、AVB footer 和 vbmeta 载荷检查通过。
- AK3 仅替换 `pulse2-boot.img`、`anykernel.sh` 的 `expected` 哈希和标题；两个 ZIP 均 `unzip -t` 通过。

## QEMU

- AFDO 与 Non-AFDO Image 均以 ARM64 QEMU 启动，Addon v1.8.0 `backend=auto` 的 kernel、显式 addon、显式 kernel、addon-to-kernel 升级、stop 全部通过。
- 日志以 `ADDON AUTO INTEGRATION PASS` 结束；无 panic、Oops 或 CFI failure。

## 真机

2026-12-08 于 RMX3888（ColorOS 17 `RMX3888_17.0.0.120(CN01)`，活动槽 `_a`）完成 AFDO 版刷入：

| 项目 | 结果 |
|---|---|
| 刷前 boot_a SHA-256 | `fad915d0fe1044067013770c7cad9cba61d7950f11292b0a8be94b3ef3902baa` |
| 刷前备份 | `F:\afdo-work\candidates\afdo-proactive-r6\boot_a-before-r6.img` |
| 写入并回读 boot_a | `c72c3964312d9bfff5309a4ee189b27571ed44a3bba4d0829c23386109ca2ea3`（与发布 boot 一致） |
| `sys.boot_completed` | `1` |
| `uname -v` | `#95-afdo-proactive-r6-test SMP PREEMPT Tue Dec 8 16:10:00 CST 2026` |
| `uname -r` | `6.1.157-android14-11-o-gdb34703cc893` |
| root | `uid=0`（KernelSU） |
| 已装模块数 | 20 |

真机复读 boot_a 全分区 SHA-256 与发布 `boot-pulse2-r95-afdo-proactive-r6-full.img` 相同，说明设备当前运行的就是本发布镜像。Non-AFDO 版未刷入真机。

Addon v1.8.1 已安装并重启生效；`control.sh status` 显示 `backend=kernel`、`owner=kernel`、`enabled=1`、`running=1`、`state=sleeping`，WebUI 三个核心文件（`app.js`、`index.html`、`style.css`）的 SHA-256 与发布源一致。

## 边界

- 没有做真机同负载性能、耗电或流畅度 A/B。
- PSI/CPU 高阈值饱和验证未执行；R6 在 QEMU 只验证低负载路径。
- 前台保护是检查-回收协作，存在目标迁移竞态窗口。
