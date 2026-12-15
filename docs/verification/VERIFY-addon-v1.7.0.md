# Pulse Kernel Addon v1.7.0 验证记录

## 模块信息

| 项 | 值 |
|---|---|
| 模块 ID | `pulse_kernel_addon` |
| 名称 | Pulse 内核附加模块 |
| 版本 | 1.7.0（versionCode 170） |
| 适用设备 | 真我 GT5 Pro（RMX3888） |
| 配套内核 | Pulse2 #91 |
| 模块 ZIP | `Pulse-Kernel-Addon-v1.7.0.zip` |
| ZIP SHA-256 | `fbe62a40b4e33a43a5bb9e53cd29d2a71cc8547d2d9e5bce9febeb0ccf154028` |

## 合并内容

- 原 Pulse 内存管理屏蔽：生成 `sys_osense_memory_config.xml` 与 `sys_memory_nirvana_config.xml`，由 NoMount 元模块接管；保留厂商交换、相机丢页缓存和 Nirvana 后台排名。
- 主动回收控制器：通过 cgroup v2 `memory.reclaim` 对冷后台工作集做小批量回收；内核支持时自动复用 Memcomp 异步批次，停用或旧内核自动回到同步。
- WebUI 合并为单页：顶部“内存概览”显示可用内存仪表盘、内存/CPU PSI、主动回收状态和统计；下方显示分组配置、启停/检查/重启、趋势和日志。

## 本版改动

- 适配 #91 的 `async_proactive` 运行时开关。
- 卸载时清理内核开关，避免残留异步主动回收状态。
- 删除安装器中不存在的 `webroot/reclaim-status.sh` 权限设置。
- 保留原有 WebUI 风格、配置持久化和回退机制。

## 构建与离线检查

- `aarch64-linux-gnu-gcc` 静态编译通过。
- `pulse-reclaim --self-test`：`PASS actions=8 failures=0`。
- 六项离线回放全部通过：idle、pressure、ineffective、foreground、cpu、stop。
- `node --check app.js` 通过；页面引用 ID 全部存在，无重复 ID。
- 412 px 手机尺寸渲染检查通过；主动回收状态、PSI、动作统计和控制区均在同一页显示；无 `reclaim.html` 跳转。

## 真机验证

- 设备：RMX3888，ColorOS 17 `RMX3888_17.0.0.120(CN01)`，槽位 `_a`。
- `ksud module install Pulse-Kernel-Addon-v1.7.0.zip` 安装成功，重启后 `/data/adb/modules/pulse_kernel_addon` 启用。
- `control.sh status` 返回 `running=1`；主动回收 `enabled=1`。
- 内核侧 `compressor=zstd`、`async_enabled=1`、`async_proactive=1`。
- WebUI 单页加载正常，配置保存和重启后恢复。

## 回退

卸载 `pulse_kernel_addon` 会停止守护进程、删除 `/data/adb/pulse-kernel-addon` 和模块自身 `my_stock`，并恢复此前被安装器停用的旧模块。旧模块目录 `pulse_bg_retention` 与 `pulse_active_reclaim` 保留。

## 未覆盖

- 未做长时间稳定性、60 应用保活、深睡、功耗和帧时间专项对照。
- 主动回收是实验功能；无压力场景不会触发实际回收。
- WebUI 渲染检查使用本地样例数据，不代表手机真实负载。
