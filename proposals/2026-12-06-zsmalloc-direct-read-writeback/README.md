# zsmalloc 写回直接读取

- 状态：候选补丁，等待合入
- 日期：2026-12-06
- 基线：Pulse2 r93 / Linux 6.1.157 / SM8650
- 补丁：[0001-mm-zsmalloc-add-direct-read-for-writeback.patch](./0001-mm-zsmalloc-add-direct-read-for-writeback.patch)

## 应用方式

在 6.1.157 源码树根目录执行：

```sh
patch -p1 < /path/to/0001-mm-zsmalloc-add-direct-read-for-writeback.patch
```

## 结论

memcomp 的批量写回路径会把多个压缩对象打包到一个目标页。原实现通过
`zs_map_object(ZS_MM_RO)` 把每个对象先复制到 zsmalloc 的 per-CPU 映射缓冲区，
再复制到写回页。跨页对象因此多一次中间缓冲区复制。

本补丁增加 `zs_obj_read()`，直接从 zsmalloc 对象的一个或两个物理页复制到
目标缓冲区，并只替换打包写回分支。解压写回分支仍保留原映射流程，因为解压器
需要连续的压缩输入缓冲区。

预期收益是减少打包写回路径的内存复制和 per-CPU 映射缓冲区占用。收益大小取决于
批量写回比例、对象跨页比例和压缩对象长度。

## 改动范围

| 文件 | 改动 |
|---|---|
| `include/linux/zsmalloc.h` | 增加 `zs_obj_read()` 声明 |
| `mm/zsmalloc.c` | 增加跨页安全的直接读取实现 |
| `mm/memcomp/writeback_batch.h` | 打包写回分支改用直接读取 |

## 行为保持

- 保留 `migrate_read_lock()` 对对象迁移的保护。
- 保留非打包写回的原有解压流程和错误处理。
- 保留对象长度和页边界判断。
- 不改变 zsmalloc 对象布局、handle 格式或导出符号集合。

## 验证边界

- 补丁已针对 r93 `kernel/common` 做 `patch --dry-run`。
- 静态检查覆盖页内对象、跨页对象和 huge class 分支。
- 本次未执行内核编译、KUnit、真机启动或性能测试；下游应重点记录
  `timing_zs_ns`、写回尾延迟、Memory PSI 和功耗变化。

## 回退

反向应用补丁即可。没有配置、kABI 或设备侧状态需要恢复。
