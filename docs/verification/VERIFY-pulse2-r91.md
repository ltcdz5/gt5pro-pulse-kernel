# Pulse2 #91 验证记录

日期：2026-12-05

## 结论

#91 在 #90 基础上把 `memory.reclaim` 的主动回收请求接入 Memcomp 持久批次与混合异步执行。生产配置和导出符号与 #90 一致，真机已写入并运行最终构建。

## 构建

- 源码树：`/home/builder/kwork/r70-arch-research/pulse2-r93-native/kernel/common`
- 相对 #90 的生产代码差异：`include/linux/memcomp.h`、`mm/memcomp.c`、`mm/vmscan.c`
- 构建：Android Clang 17.0.2，`KBUILD_BUILD_VERSION=91`
- `uname -v`：`#91 SMP PREEMPT Sat Dec 5 04:05:06 CST 2026`
- `uname -r`：`6.1.157-android14-11-o-gdb34703cc893`（未加后缀）

## 产物

| 文件 | 大小 | SHA-256 |
|---|---:|---|
| `Image.r91` | 37,440,000 | `1457a9af974e7241dacf6a957a2ce77f9b277f009d954782689a70467339e336` |
| `boot-pulse2-r91-full.img` | 201,326,592 | `2d55e7b0a33fa671ee8519378cf7645055fa4498f0201bc0983b288268efdc88` |
| `boot-pulse2-r91-small.img` | 37,707,776 | `2aae315ff4bc70d4fa0b2efbcd37e874b7bf380baacb286ed06cd15b7507ccd5` |
| `Pulse2-AK3-RMX3888-17.0.0.120-91.zip` | 15,932,347 | `df7db2c9d9eb5111937a28e1495d0e6559a397ffd88b7707098653afb94d7e30` |

boot 头 cmdline 保持 #90 的生产配置：

```
memcomp.compressor=zstd memcomp.codec_wait=1 memcomp.early_free=1
memcomp.partial_harvest=1 memcomp.async_urgent=1
```

## 闸门

- `.config` 与 #90 逐字节一致：`6cb65070…`。
- `vmlinux.symvers` 与 #90 逐字节一致：`d5d991e9…`，无新增或删除导出。
- 厂商模块 CRC：vendor_boot 490、vendor_dlkm 439、system_dlkm 60；CRC 失配 0，既有缺失 28 / 28 / 0 无新增。
- `mc_accept.sh` 相对更早 6.1.157 基线仍报 10 个继承的 `zstd_*` CRC 差异，来自 #52 的 Zstd 1.6.0 升级，与 #90 相同，不是本版引入。
- 双 OEM 公钥证书闸门通过，两张 1357 字节公钥在证书列表与 `Image` 内。

## AK3 放宽校验（2026-12-05 同版本替换）

- 旧问题：精确机型、完整 boot SHA 白名单和分区大小限制过严，部分 `.120` 设备或 Recovery 环境误报失败。
- 新策略：Oplus 厂商属性任一为 `oplus`、Android 17、目标 `boot` 内嵌 Linux 内核版本不低于 `6.1.157`；当前 `boot` SHA-256 仅提示；分区大小仅打印。
- 强校验仍保留：包内 `pulse2-boot.img` SHA-256 `2d55e7b0a33fa671ee8519378cf7645055fa4498f0201bc0983b288268efdc88`，写入后回读校验。
- 真机只读值：`ro.product.product.manufacturer=oplus`、Android `17`、`6.1.157-android14-11-o-gdb34703cc893`、`boot_a` `201326592` 字节。
- 离线验证：`verify_relaxed_ak3.py` 返回 `STATIC_RELAXED_AK3_PASS`。
- Kernel Flasher：安装脚本在真机正常执行；当前已安装 #91 时会打印已安装并退出。
- Recovery：仅完成脚本级静态验证，尚未实机刷写。

## 功能验证

- sysfs 探针：`async_proactive` 初始 `0`，写 `1` 后读回 `1`，写 `0` 后读回 `0`。
- 单 memcg 3 对：异步回收延迟中位数 `1.183 s → 0.939 s`（−20.6%），请求 CPU `1.155 s → 0.833 s`（−27.9%），全系统忙碌 CPU `1.17 s → 0.95 s`（−18.8%）；净释放 `37.49 → 37.22 MB`（−0.7%）。
- 双 memcg 并发：延迟约 −21%，请求 CPU 约 −27%；两个 memcg 各释放约 37 MB；Phase 1 只回收 A 时 B 基本不变。
- 异步统计：单组 `async_batches=290`、`async_payloads=9,243`、`pending_pages=0`；双组 `async_batches=864`、`async_payloads=27,539`、`pool_empty=65`、`pending_pages=0`。
- 数据完整性：上述测试均完成回读校验，无 panic、Oops、WARN 或 OOM。

以上为 ARM64 QEMU TCG 结果，不是真机帧时间或功耗数据。

## 真机

- 写入 `boot_a`，回读与 `boot-pulse2-r91-full.img` 一致，重启后 `sys.boot_completed=1`、槽位 `_a`。
- `uname -v` 为 `#91 SMP PREEMPT Sat Dec 5 04:05:06 CST 2026`。
- `compressor=zstd`、`async_enabled=1`、`async_proactive=1`；Pulse Kernel Addon v1.7.0 已生效。

## 未覆盖

- 真机 60 应用保活、长时稳定性、深睡、功耗和帧时间专项未做。
- `memory.reclaim` 异步批次共享全局异步池；并发很高时可能出现 `pool_empty`，此时自动回退同步，不保证所有请求都走异步。
- QEMU TCG 数据只用于同环境相对比较，不能替代真机结论。
