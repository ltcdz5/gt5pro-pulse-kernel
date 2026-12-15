# Pulse 内核附加模块

KernelSU 模块 ID 为 `pulse_kernel_addon`，整合两部分功能：

- **内存管理屏蔽**：按当前系统版本生成 OSense/Nirvana 配置覆盖，保留必要的厂商交换、相机丢页缓存和后台排名机制。
- **主动回收控制器**：优先使用 Pulse2 R6 的原生内核控制面；旧内核没有 `proactive_owner` 接口时自动回退到 Addon daemon，通过 cgroup v2 `memory.reclaim` 对冷后台工作集执行小批量、带冷却和预算的回收。
- **压缩执行模式**：`compression=sync` 为逐页同步，`compression=batch` 为批量同步；R2-B 内核已删除软件异步，`compression=async` 会自动回退到逐页同步。批量深度由内核启动参数决定。执行方式与 `backend` 独立；新内核通过 `exec_mode` 即时切换，旧内核没有该节点时自动退回原有行为。

适用于真我 GT5 Pro（RMX3888）和 Pulse2 #91 及带原生主动回收控制器的实验内核。模块不修改系统分区、不新增内核线程、不恢复 cMem、dynaZram 或 UFS 换出。

## 构建

需要 `aarch64-linux-gnu-gcc`、`zip` 和 Python 3。执行：

```sh
./package.sh
```

产物为 `Pulse-Kernel-Addon-v1.9.4.zip`。WebUI 单页文件位于 `webroot/`；主动回收控制器源码位于 `src/pulse-reclaim.c`。

## 元模块支持

从 Addon 1.9.3 起，OSense/Nirvana 配置在模块启动时生成到顶层 `my_stock/` 目录，不再调用任何单一元模块的专用命令，改为由支持 ColorOS `my_stock` 分区的元模块统一挂载。元模块必须能够挂载该分区，配置才会生效。

- NoMount、NoMount-Suite、ZeroMount 默认扫描 `my_stock`，已核对对应上游源码；NoMount 已完成真机安装与规则映射验证。
- Hybrid Mount 默认管理 `my_stock`。
- Magic Mount-rs 的 `Tools-cx-app` 实现需要在 `extra_mount` 中加入 `my_stock`；`KernelSU-Modules-Repo` 实现从模块的 `system/` 子树读取，不支持当前顶层布局。
- KernelSU 官方 `meta-overlayfs` 当前只处理标准分区，不支持当前 `my_stock` 顶层布局。

没有可挂载 `my_stock` 的元模块时，模块本身仍可提供 WebUI 和主动回收控制，但 OSense/Nirvana 配置不会覆盖到系统。

多个模块同时提供同名 `my_stock/etc/extension/*.xml` 时，不同元模块可能选择不同来源。若需要固定使用本模块的配置，请禁用或在元模块中排除其他同路径模块。该情况属于模块共存冲突，不影响 NoMount、NoMount-Suite、ZeroMount、Hybrid Mount 等主流元模块的正常适配。

## 安装与回退

在 KernelSU 管理器中安装 ZIP 并按提示重启。安装脚本会停用旧的 `pulse_bg_retention` 与 `pulse_active_reclaim` 模块，保留其目录作为回退副本。新模块卸载后删除自身生成的状态和覆盖文件，不删除旧模块目录；存在 `exec_mode` 的内核会先把执行方式复位到 `page`，再清理 `async_proactive`，避免残留 batch/async 状态。

主动回收状态目录为 `/data/adb/pulse-kernel-addon`。旧版 `/data/adb/pulse-active-reclaim/reclaim.conf` 会在首次启动时迁移。

主动回收配置位于模块内的 `config/reclaim.conf`，`enabled=0` 可保持关闭。`compression=sync|batch` 选择执行方式，`backend=auto|kernel|addon` 选择回收控制权。模块 WebUI 在同一页面显示 Memcomp、厂商策略和主动回收状态，不需要跳转。

## 设计边界

控制器只在内存压力、PSI 和可用内存水位同时满足条件时扫描后台 cgroup，并保护前台、近期活跃应用、系统服务、相机、输入法和游戏。单次回收、全局时间窗口、应用冷却和 CPU 忙闸门均有限制。无压力时不扫描应用 cgroup。默认 `backend=auto`：新内核使用原生控制器，旧内核自动使用 Addon daemon；也可显式设为 `backend=kernel` 或 `backend=addon`。

`backend` 决定谁拥有主动回收控制权（`kernel` / `addon` / `none`），`compression` 决定压缩执行方式（`sync` / `batch`）。两者独立配置：默认 `compression=sync`；批量深度由内核启动参数决定；关闭模块时会清理内核控制器的 owner/enabled 状态，并回到逐页同步。

主动回收是实验功能。它不会强制维持固定空闲内存，也不承诺所有应用都被回收或保活。建议先保持默认配置，观察 WebUI 中的动作、有效释放量、PSI 和 direct reclaim 变化。

## WebUI

同一页面提供物理内存、Memcomp 压缩池、逐页同步/批量同步、算法、回收控制权、厂商屏蔽状态，以及主动回收的实时 PSI、动作统计、回收日志、配置摘要和启停/立即检查/重启控制。R2-B 内核下后台异步按钮显示为已移除。

Scene 已适配 Memcomp 数据显示，可在现有场景工具中查看压缩状态。

## 作者与项目

作者：Pulse · ltcdz5  
项目地址：<https://github.com/ltcdz5/gt5pro-pulse-kernel>

## 参考

- [OnePlusOSS SM8650 内存管理源码](https://github.com/OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_sm8650/tree/oneplus/sm8650_v_15.0.0_oneplus12/vendor/oplus/kernel/mm)：hybridswapd 的水位、时间窗口预算、空轮退避和 CPU 闸门思路。
- [ACLaniakea/coloros-pad-fixes](https://github.com/ACLaniakea/coloros-pad-fixes)：ColorOS 内存回收、refault 和亮屏窗口排查参考。
- [ferstar/kernel_manifest](https://github.com/ferstar/kernel_manifest)：Memcomp 监控数据项参考，页面和数据读取为独立实现。
- [KernelSU](https://kernelsu.org/guide/module.html)：模块安装与 WebUI。元模块挂载由用户另行安装的独立元模块提供。

模块源码与发布仓库脚本采用 GPL-2.0。二次分发请保留来源和许可证。
