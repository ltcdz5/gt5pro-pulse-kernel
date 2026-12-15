# Pulse Kernel Addon v1.9.3 验证记录

日期：2026-12-12

## 产物

- ZIP：`Pulse-Kernel-Addon-v1.9.3.zip`
- SHA-256：`78ca9891f0c702263310d015332a7268768c256288436363a12fcd76f7149185`
- ARM64 daemon：`995985f25c48fac2663961c627508732987de88ab22c338f164869829abebc57`
- versionCode：`193`

## 脚本与 WebUI

- 7 个模块 shell 脚本 `sh -n` 通过。
- `package.sh` `bash -n` 通过。
- `tests/profiles-mock.sh` PASS。
- `bin/pulse-reclaim-host --self-test` PASS。
- `node --check webroot/app.js` 通过。
- `tests/webui.cjs` PASS，覆盖动态内核版本、图例、动作增量、日志复制、来源链接、风险提示和 320px 布局。

## 元模块适配

Addon 1.9.3 不再调用单一元模块的专用 CLI。OSense/Nirvana 配置在模块树内生成到顶层 `my_stock/etc/extension/`，由支持该分区的元模块统一挂载。

- NoMount：真机规则表将两份 XML 映射到 `pulse_kernel_addon`，实际文件哈希一致。
- Hybrid Mount 6.2.6 默认 OverlayFS：运行时把 `pulse_kernel_addon` 列为 overlay 模块，`/my_stock/etc` 的活动 lowerdir 包含模块目录，实际文件哈希一致。
- NoMount-Suite、ZeroMount：上游源码默认扫描 `my_stock`。
- Magic Mount-rs：`Tools-cx-app` 版本需要配置 `extra_mount=my_stock`；KernelSU-Modules-Repo 版本和官方 `meta-overlayfs` 不支持当前顶层布局。

多个模块提供同名 `my_stock/etc/extension/*.xml` 时可能发生共存冲突；需要固定来源时，禁用或在元模块中排除另一个同路径模块。

## 边界

- WebUI 数据来自实验内核节点；不同内核版本的可写节点和统计项可能不同。
- 慢读率没有表现出稳定收益，不能据此宣称前台延迟改善。
- 软件异步是准备放弃的旧路径，默认关闭，不建议开启。
