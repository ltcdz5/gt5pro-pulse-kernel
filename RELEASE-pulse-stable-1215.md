# Pulse Stable 1215

适用于真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17 `RMX3888_17.0.0.120(CN01)`）。

本版是第一个以精简 Memcomp 执行架构为基础、并系统对照原厂内核补齐回收/KMI 兼容导出的稳定版本。默认逐页同步，8 页同步批量可手动切换。

## 两个构建

| 版本 | 编译方式 |
|---|---|
| AutoFDO | ThinLTO + AutoFDO |
| ThinLTO | ThinLTO |

两版源码和功能相同，配置差异只有 `CONFIG_AUTOFDO_CLANG`。

## 本版改动

- 恢复原厂 `struct scan_control` 128 B 布局，`android_vendor_data1` 回到偏移 120。
- 恢复 9 个 MGLRU/回收 hook及其 traceiter，并导出 `isolate_folio`。
- 补充 `ufshcd_dealloc_host` 兼容导出。
- 保留 R2-B 的逐页同步、8 页同步批量、共享 reclaim context、ctxfix、尾批/部分批、失败回滚和 PGSTEAL 补记。
- 软件异步路径已删除；`async_enabled` 返回 `unavailable`，`exec_mode=async` 返回 `EOPNOTSUPP`。
- 保留 ThinLTO、AutoFDO、CFI、SCS 与既有 Memcomp 改动；PGO/BOLT 仅保留历史构建脚本，不是本版交付能力。

## 验证结果

QEMU 使用 40 MiB 工作集、512 MiB guest：

| 场景 | 结果 |
|---|---|
| AutoFDO 逐页 | 2432 页回收，回读 PASS |
| AutoFDO 8 页批量 | 304 批 / 2432 页，回读 PASS |
| AutoFDO 尾批 | 312 批 / 2490 页，回读 PASS |
| AutoFDO 32 页批量（仅 QEMU 回归，不是交付上限） | 76 批 / 2432 页，回读 PASS |
| AutoFDO page→batch | 切换后 288 批 / 2304 页，pending=0 owner=0，回读 PASS |
| AutoFDO batch→page | 切换后 304 批 / 2432 页，pending=0 owner=0，回读 PASS |
| ThinLTO 逐页 / 8 页批量 | 各 2432 页回收，回读 PASS |

`scan_control` 为 128 B，`memcomp_deferred` 为 208 B。两版 `vmlinux.symvers` 都是 15,639 行且哈希一致；R2-B 基线原有的 15,610 项导出没有丢失或 CRC 改变。

交付的 boot 默认逐页同步，可在 Addon 中切换到 8 页同步批量；32 页批量仅作 QEMU 回归，不是本版默认或交付上限。软件异步路径已删除，`async_enabled` 返回 `unavailable`，`exec_mode=async` 返回 `EOPNOTSUPP`。

模块静态门禁方面，490 项是本次检查的样本：488 个常规厂商模块加同树 `rfkill.ko`、`libarc4.ko`，缺失 0、CRC 不符 0；它不代表整机所有模块都已逐一验证。

本版已完成构建一致性、KMI、模块依赖和 QEMU 全场景回读门禁，理论上可用于日常稳定运行。上表是功能回归，不作为量化性能承诺；R2-B 同执行路径此前完成过 1 GiB page/batch 三对真机回读，8 页批量均值约快 4.7%，可作为同一执行路径的稳定性和方向参考。

## 文件说明

| 文件 | 用途 |
|---|---|
| `Pulse2-AK3-RMX3888-17.0.0.120-pulse-stable-1215-afdo.zip` | AutoFDO AK3 刷机包 |
| `Pulse2-AK3-RMX3888-17.0.0.120-pulse-stable-1215-thinlto.zip` | ThinLTO 对照 AK3 |
| `boot-pulse2-afdo-pulse-stable-1215-full.img` | AutoFDO 完整 boot |
| `boot-pulse2-thinlto-pulse-stable-1215-full.img` | ThinLTO 完整 boot |
| `Pulse-Kernel-Addon-v1.9.4.zip` | 配套 Pulse Kernel Addon |
| `source-pulse-stable-1215.tar.gz` | 脱敏源码、配置、构建脚本和补丁 |
| `SHA256SUMS` | 附件校验值 |

## 刷入后确认

```sh
adb shell getprop sys.boot_completed
adb shell getprop ro.boot.slot_suffix
adb shell uname -v
adb shell uname -r
adb shell su -c 'cat /sys/kernel/mm/memcomp/exec_mode'
adb shell su -c 'cat /proc/cmdline'
```

两版 `uname -v` 都应包含 `#95-pulse-stable-1215`。`uname -r` 必须保持 `6.1.157-android14-11-o-gdb34703cc893`。cmdline 应包含 `memcomp.sync_batch_pages=8`，默认 `exec_mode` 为 `page`。

启动失败时，用刷前备份的 boot 写回当前活动槽；只操作 `boot_a` / `boot_b`，不要刷写其他分区。
