# Pulse2 #95 R2-B no-acomp 构建输入

本目录是 R2-B 同步执行实验版的构建输入说明。完整源码、厂商源码、配置、符号表、AutoFDO profile 和验证日志见 Release 的 `pulse2-r95-r2b-noacomp-source.tar.gz`。

## 构建组合

- 功能基线：Pulse2 #95 Batch8。
- 本版删除 Memcomp 软件 workqueue 异步池、异步请求、异步 KUnit 和不可达硬件 acomp 池。
- 保留逐页同步、同步批量、共享 reclaim context、ctxfix、partial/tail flush、失败回滚和 PGSTEAL 补记。
- 默认 `exec_mode=page`；发布 boot 的 `memcomp.sync_batch_pages=8` 只指定批次上限，手动切换 `exec_mode=batch` 才进入 8 页同步批量。

## 配置

- `config.r95-afdo-r2b-noacomp`：ThinLTO + AutoFDO。
- `config.r95-nonafdo-r2b-noacomp`：同一配置，仅关闭 `CONFIG_AUTOFDO_CLANG`。

两版 `vmlinux.symvers` 应一致。AutoFDO profile 使用 `kernel-r95-douyin-lowweight.afdo`。

## 验证

真机数据、QEMU 回归、产物哈希和未完成边界见仓库根 [R2-B 验证](../../../docs/verification/VERIFY-pulse2-r95-r2b-noacomp.md)。

本版不提供软件异步执行模式；`async_enabled` 读回 `unavailable`，`exec_mode=async` 返回 `EOPNOTSUPP`。
