# Pulse 内核附加模块 v1.6.0 验证记录

## 模块信息

| 项 | 值 |
|---|---|
| 模块 ID | `pulse_kernel_addon` |
| 名称 | Pulse 内核附加模块 |
| 版本 | 1.6.0（versionCode 160） |
| 适用设备 | 真我 GT5 Pro（RMX3888） |
| 配套内核 | Pulse2 #90 |
| 模块 ZIP | `Pulse-Kernel-Addon-v1.6.0.zip` |
| ZIP SHA-256 | `153581846d45b732f8ed55fffa63a95af41a2232c6d0dfbd52b2576262ac9b6f` |
| 源码包 | `Pulse-Kernel-Addon-v1.6.0-source.tar.gz` |
| 源码包 SHA-256 | `64918beea614cea2e6736b2a20611df3927bff62442da5ca85445ee61e5bc22e` |

## 合并内容

- 原 `Pulse 内存管理屏蔽 v1.5.0`：生成 `sys_osense_memory_config.xml` 与 `sys_memory_nirvana_config.xml`，由 NoMount 元模块接管；保留厂商交换、相机丢页缓存和 Nirvana 后台排名。
- 原 `Pulse 主动回收 v0.1.2`：用户态守护进程，通过 cgroup v2 `memory.reclaim` 对冷后台工作集做小批量回收；默认 `enabled=1`，沿用原模块配置。
- WebUI 合并为单页：顶部“内存概览”显示可用内存仪表盘、内存/CPU PSI、主动回收状态和统计；下方“主动回收控制”显示分组配置、启停/检查/重启、趋势和日志。没有独立回收页，也没有“打开控制面板”入口。

## 构建与离线检查

- `aarch64-linux-gnu-gcc` 静态编译通过。
- `pulse-reclaim --self-test`：`PASS actions=8 failures=0`。
- 六项离线回放全部通过：idle、pressure、ineffective、foreground、cpu、stop。
- `node --check app.js` 通过；页面引用 ID 全部存在，无重复 ID。
- 412 px 手机尺寸渲染检查通过；主动回收状态、PSI、动作统计和控制区均在同一页显示；无 `reclaim.html` 跳转。
- ZIP 内容检查：19 个文件；旧独立页和重复状态脚本已移除。

## 真机验证

- 安装：`ksud module install Pulse-Kernel-Addon-v1.6.0.zip`，重启后 `/data/adb/modules/pulse_kernel_addon` 启用。
- 设备：RMX3888，ColorOS 17 `RMX3888_17.0.0.120(CN01)`，槽位 `_a`，`sys.boot_completed=1`，`uname -v` 仍为 `#90 SMP PREEMPT Thu Dec 3 00:54:56 CST 2026`。
- 新模块状态：`ksud module list` 显示 `pulse_kernel_addon` 已启用，`web=true`、`action=true`。
- 主动回收：`control.sh status` 返回 `running=1`；守护进程运行于 `pulse_kernel_addon/bin/pulse-reclaim --daemon`；状态目录为 `/data/adb/pulse-kernel-addon`。
- 配置迁移：旧模块 `config/reclaim.conf` 已迁移到新状态目录，内容逐行一致；默认 `enabled=1`。
- 内存屏蔽：`/data/adb/modules/pulse_kernel_addon/my_stock/etc/extension` 生成两份 XML，分别与 `/my_stock/etc/extension` 读回内容 `cmp` 一致。
- Memcomp：`compressor=zstd`、`async_enabled=1`，未被模块安装改变。
- 旧模块：`pulse_bg_retention` 与 `pulse_active_reclaim` 已标记 `disable`，目录保留；新模块卸载时只恢复此前确被它停用的旧模块。
- WebUI：`index.html`、`app.js`、`style.css` 与仓库构建输入 SHA-256 一致；本地 412 px 渲染检查显示单页布局正常。

## 回退

安装前备份：

- `/data/local/tmp/pulse-modules-backup-20261204-001256.tar.gz`，SHA-256 `cb68b55d1c9b6b5ecf09611b5ab47df0b31cfdde313fabdf41597ca6d1efc40d`。
- `/data/local/tmp/pulse-active-reclaim-state-20261204.tar.gz`，SHA-256 `a6c6d9df8a4e12dff5e6315a3bb5953381ed143ade48058a3122c2f12f7b6a69`。

旧模块目录仍在 `/data/adb/modules/pulse_bg_retention` 和 `/data/adb/modules/pulse_active_reclaim`，但当前为禁用状态。卸载 `pulse_kernel_addon` 会停止守护进程、删除 `/data/adb/pulse-kernel-addon` 和模块自身 `my_stock`，并恢复此前被安装器停用的旧模块。

## 未覆盖

- 未做长时间稳定性、60 应用保活、深睡、功耗和帧时间专项对照。
- 主动回收是实验功能；本轮真机可用内存较高，未触发实际回收动作，不能据此评价高压收益。
- WebUI 渲染检查使用本地样例数据，不代表手机真实负载。
- 未在真机重新执行 AK3 刷写；本次通过 KernelSU 模块安装和重启验证。

