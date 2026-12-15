# Pulse Kernel Addon v1.8.1 验证记录

## 模块信息

| 项 | 值 |
|---|---|
| 模块 ID | `pulse_kernel_addon` |
| 版本 | 1.8.1（versionCode 181） |
| 适用设备 | 真我 GT5 Pro（RMX3888） |
| 配套内核 | Pulse2 R6 主动回收实验内核（AFDO / 非 AFDO 均可） |
| 模块 ZIP | `Pulse-Kernel-Addon-v1.8.1.zip`（566,468 B） |
| ZIP SHA-256 | `22ac23e424a1054be81de470aa7afdd266680e7ec7f5ea1b3b1a868622413396` |
| 源码包 | `Pulse-Kernel-Addon-v1.8.1-source.tar.gz` |
| 源码 SHA-256 | `5df20bd78acabbe9ad27cecb63c724cd4f06beab9ef1502aac8df6335594715d` |

## 相对 1.8.0 的改动

- 控制方式文案改为“内核控制 / 模块控制”，不再显示“原生内核”等实现术语。
- 回收趋势图图例独立成四行并标注图形与单位：内存已用面积（占总容量 %）、内存 PSI 虚线（%）、CPU PSI 点线（%）、本次新增动作柱（个）。
- 柱状值改为相邻采样 `actions` 差值（含计数归零处理），累计动作只显示在图头；`actions/effective/released_kb/scans` 均已确认为累计值。
- 回收日志增加一键复制，成功/失败均有状态反馈，点击不改变日志 details 展开状态。
- About 中内核版本从设备 `uname -v` 动态解析，附加模块版本单独成行；GitHub `@ltcdz5` 与酷安 `@天玑1100逆天功耗` 均为可点击链接。
- 风险提示移至底栏最后一项，删除“安装前请备份当前 boot”和“实验版本”小字。
- 内存已用/总容量横排；压缩池四卡片 2×2 等宽；390px 与 320px 无横向溢出、无标签挤压。

## 构建与自动化检查

- `aarch64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror -std=gnu11` 编译通过，`pulse-reclaim-aarch64` SHA-256 与 1.8.0 相同（`995985f25c48fac2663961c627508732987de88ab22c338f164869829abebc57`），C 控制逻辑未改。
- `pulse-reclaim-host --self-test`：`self-test PASS actions=8 failures=0`。
- `node --check webroot/app.js` 通过。
- `node tests/webui.cjs` 通过：动态内核版本、图例与增量、复制日志、作者链接、底栏风险、320px 布局。
- 截图：`tests/out/webui-390.png`、`tests/out/webui-320.png`。

## 真机验证

2026-12-08 在 RMX3888（ColorOS 17 `RMX3888_17.0.0.120(CN01)`，活动槽 `_a`）安装并重启：

- 模块版本：`1.8.1 / versionCode 181`。
- `control.sh status`：`backend=kernel`、`owner=kernel`、`enabled=1`、`running=1`、`state=sleeping`。
- 设备端 `webroot/app.js`、`index.html`、`style.css` 的 SHA-256 与发布源一致。

## 边界

- 所有权是协作协议，不是对任意 root 客户端的强制隔离。
- 没有做长期稳定性、功耗、帧时间或回收延迟真机 A/B。
- QEMU 与离屏 WebUI 测试不等于手机日常负载表现。
