# zsmalloc 跨页对象直接写入

- 状态：候选补丁，等待合入
- 日期：2026-12-06
- 基线：Pulse2 r93 / Linux 6.1.157 / SM8650
- 补丁：[0001-mm-zsmalloc-add-zs_obj_write.patch](./0001-mm-zsmalloc-add-zs_obj_write.patch)
- 上游来源：Sergey Senozhatsky，`[PATCH v9 14/19] zsmalloc: introduce new object mapping API`，2025-02-27，https://lists.openwall.net/linux-kernel/2025/02/27/414

## 应用方式

在 6.1.157 源码树根目录执行：

```sh
patch -p1 < /path/to/0001-mm-zsmalloc-add-zs_obj_write.patch
```

## 结论

memcomp 的压缩结果写入目前全部经过 `zs_map_object(ZS_MM_WO)`。6.1 的
zsmalloc 对跨页对象返回 per-CPU 映射缓冲区，调用方先写入缓冲区，
`zs_unmap_object()` 再把缓冲区复制到两个物理页。跨页对象因此需要两次
数据复制。本补丁增加 `zs_obj_write()`，把压缩结果直接写入目标页，省掉
中间缓冲区。

补丁已在 Pulse2 r93 源码树上完成增量编译、导出符号检查和厂商模块 CRC
闸门。真机启动、KUnit 和性能 A/B 尚未执行，结论仍是候选状态。

## 改动范围

| 文件 | 改动 |
|---|---|
| `include/linux/zsmalloc.h` | 增加 `zs_obj_write()` 原型 |
| `mm/zsmalloc.c` | 增加直接写入实现，复用 `migrate_read_lock()` 保护对象迁移 |
| `mm/memcomp.c` | 两处 `zs_map_object(ZS_MM_WO)` 写入改为 `zs_obj_write()` |

`CONFIG_MEMCOMP=y`，`CONFIG_ZSMALLOC=y`，因此新函数只在同一个内核镜像内
使用，不添加 `EXPORT_SYMBOL`，不改变导出符号集合。

## 与上游实现的差异

- 适配 6.1 的 `struct page`、`migrate_read_lock()` 和
  `kmap_local_page()`，没有引入上游的 `struct zpdesc`。
- 只移植 `zs_obj_write()`，不移植同一系列的 `zs_obj_read_begin()`、
  `zs_obj_read_end()` 和 handle 生命周期改动。
- 上游公式直接用 `mem_len - sizes[0]` 计算第二页长度。本实现用
  `min_t(size_t, mem_len, PAGE_SIZE - off)` 显式处理 `mem_len` 落在
  第一页内的情况，再决定是否写第二页，避免依赖类大小与页偏移之间的
  隐含前提。
- 不导出新符号。若以后 memcomp 改为模块，需要重新评估导出和 CRC 影响。

## 验证结果

详细命令和原始输出见 [VERIFICATION.md](./VERIFICATION.md)。

| 项目 | 结果 |
|---|---|
| 增量编译 | `BUILD_OK`，25 秒，改动文件无 warning/error |
| `vmlinux.symvers` | 15610 行不变，diff 0 行 |
| 新导出符号 | 0；`System.map` 中 `zs_obj_write` 为本地 `T` 符号，无 `__ksymtab` |
| 厂商 CRC 闸门 | vendor_boot 490、vendor_dlkm 439、system_dlkm 60 个模块，CRC 不符 0 |
| checkpatch | 仅提示 `BUG_ON()`（与同文件 `zs_map_object()` 一致）和缺少提交信息/Sign-off |
| Image | 37,440,000 字节，SHA-256 `8b634eec9c5bf4d4ce41323a58f6d3fa6b21f7e72114242ed97a0c7c6e9fa0bf` |

CRC 闸门报告的 28 个 `TRUE missing` 来自既有的 hmbird/SCX 模块族，9 个
`unknown` 是 `cfg80211.ko` / `mac80211.ko` 的模块间引用，均与本补丁无关。

## 风险

- 只有跨页对象能获得收益。页内对象原本就是直接映射，不走缓冲区。若
  memcomp 的实际写入以页内对象为主，收益会很小。
- 直接写入依赖 `migrate_read_lock()` 阻止对象迁移，锁顺序与
  `zs_map_object()` 相同；尚未做并发和迁移压力测试。
- 未做真机启动、回读校验、KUnit 和功耗/帧时间 A/B。当前只能确认编译、
  导出符号和厂商模块 CRC 没有回归。

## 回退

反向应用补丁即可。没有配置、kABI、导出符号或设备侧状态需要恢复。

## 后续验证

1. 增加 KUnit 用例，覆盖页内对象、跨页且数据越过第一页、跨页但数据只占
   第一页、huge class 四种边界。
2. 在真机上读取 `/sys/kernel/mm/memcomp/stat` 的 `timing_zs_ns`，并临时
   统计跨页写入比例。若跨页比例过低或 `timing_zs_ns` 落在噪声带内，否决
   该优化。
3. 做单变量 A/B，记录压缩/回读尾延迟、Memory PSI、帧时间 P95/P99 和
   平均功耗。未经机主授权不刷机。
