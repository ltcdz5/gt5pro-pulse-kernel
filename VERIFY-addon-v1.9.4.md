# Pulse Kernel Addon v1.9.4 验证记录

日期：2026-12-13

## 产物

- ZIP：`Pulse-Kernel-Addon-v1.9.4.zip`
- SHA-256：`4e6d936f7253b01843fa7c0bac8e382c652b37f3f012a2876bfebdb4818838fd`
- ARM64 daemon：`995985f25c48fac2663961c627508732987de88ab22c338f164869829abebc57`
- versionCode：`194`

## R2-B 适配

- `control.sh` 新增 `async_supported`，读取 `async_enabled=unavailable` 时不接受 async。
- 配置中的 `compression=async` 会自动回退 `sync`；`set-mode async` 直接返回 `async execution removed in this kernel`，退出码 2。
- `post-fs-data.sh` 在 async 不可用时回退 sync，避免启动时无效写入。
- WebUI 隐藏 async 按钮并显示“后台异步（已移除）”，`setOption` 拒绝 async。

## 手机验证

设备 RMX3888，运行 R2-B no-acomp，`exec_mode` 支持 page/batch，`async_enabled=unavailable`。

- `set-mode async`：输出 `async execution removed in this kernel`，exit 2，配置保持 batch。
- `set-mode sync`：`execution=page`，`exec_mode=page`。
- `set-mode batch`：`execution=batch`，`exec_mode=batch`。
- `pulse-reclaim` daemon 不存在；backend=kernel 下没有常驻扫描进程。
- `trace_global=0`，Traceur 进程未运行。

## 脚本与 WebUI

- `bin/pulse-reclaim-host --self-test` PASS。
- `node --check webroot/app.js` 通过。
- WebUI 的 async 按钮逻辑已静态检查；当前环境没有 Playwright，未重跑浏览器测试。
- 元模块挂载逻辑沿用 1.9.3，本次没有修改，也没有重新验证。

## 边界

- 软件异步已从 R2-B 执行路径删除，WebUI 只保留 page/batch。
- 本记录不重新声明 1.9.3 的元模块真机验证结果。
