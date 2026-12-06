# MGLRU 并发回收时提前推进 memcg generation

- 状态：候选分析，暂不提交代码补丁
- 日期：2026-12-06
- 基线：Pulse2 r93 / Linux 6.1.157 / SM8650
- 来源：Ridong Chen，`[RFC patch] mm/mglru: advance memcg generation when reclaimers pile up`，2026-11-19，https://lists.openwall.net/linux-kernel/2026/11/19/615

## 结论

这是一个针对 Android 全局 direct reclaim 尾延迟的 RFC。多个回收者同时进入
`shrink_many()` 时，可能集中到少数非空 old bin，堆在同一批 memcg 上。作者在
24 CPU x86_64 + zram 的复现里把 p99 从 8.06 ms 降到 6.25 ms，`>=10ms`
调用从 3240 降到 894。

收益有明确数据，但补丁尚未上游合入，且需要改 6.1 的 `pglist_data` 布局。
建议先做最小适配和编译/闸门验证，再决定是否真机测试。

## 问题

Android 上 memcg 主要用于分组和统计，很少设置硬限制，所以 direct reclaim
通常走全局回收的 `shrink_many()`。并发回收者各自随机选一个 old bin，当只有
少数 old bin 非空时，它们会落到同一批 memcg 上，回收延迟被放大。

RFC 在每个 node 统计 `shrink_many()` 的回收者数量。遍历 bin 前，如果回收者
数量大于非空 old bin 数量，并且推进 generation 能增加可用 bin，就把 old bin
拼到同索引的 young bin 前面，并推进 generation。条件在
`memcg_lru->lock` 下再次检查。

## 外部测试数据

作者在 x86_64（i7-13700HX，24 CPU，zram swap）上复现：64 个 memcg 各自
反复换入换出 24 MiB anon 内存，16 个线程循环向 root 的
`memory.reclaim` 写 128K，每次运行 120 秒，同一 boot 内 A/B/A/B/A/B
交替。

| 指标 | A | B | 变化 |
|---|---:|---:|---:|
| p50 | 1.95 ms | 2.08 ms | +6% |
| p95 | 4.88 ms | 4.29 ms | −12% |
| p99 | 8.06 ms | 6.25 ms | −22% |
| p99.9 | 13.08 ms | 10.40 ms | −20% |
| 平均 | 2.32 ms | 2.32 ms | 0% |
| `>=10ms` 调用数 | 3240 | 894 | −72% |

代价是每次调用多访问约 7% 的 memcg（`shrink_one()` 调用数 118 → 126），
表现为 p50 上升。anon refault、`pswpin` 和 `pswpout` 在 A/B 之间相差 2%
以内。

这些是作者环境的数据，不是 GT5 Pro 实测。

## 6.1 适配要点

1. `struct lru_gen_memcg` 在 6.1 里有 `ANDROID_KABI_RESERVE(1)` 和
   `ANDROID_KABI_RESERVE(2)`。新增 `atomic_t nr_reclaimers` 不能直接追加，
   应使用 `ANDROID_KABI_USE(1, atomic_t nr_reclaimers)` 占用预留槽，保持
   结构体大小和后续字段偏移不变。
2. 6.1 的 `shrink_many()` 与 RFC 基线不同：`lruvec` / `memcg` 在
   `restart:` 内初始化，`pos` 是 `const struct hlist_nulls_node *`，遍历使用
   `hlist_nulls_for_each_entry_rcu()`。移植时要保留 6.1 的 RCU 遍历和
   `op` 处理，只加入回收者计数、重新读取 generation、stale 检查和提前
   splice。
3. splice 逻辑直接操作 `hlist_nulls` 的 `next` / `pprev`。必须按 6.1 的
   链表实现逐行核对，不能只凭编译通过判断正确。
4. `get_random_u32_below()`、`get_memcg_bin()`、`get_nulls_value()` 和
   `hlist_nulls_empty()` 在 6.1 可用，但仍需确认头文件和 RCU 变体。

## 风险

- `struct pglist_data` 是核心结构，必须使用 KABI reserve。新增字段或改变
  偏移会影响厂商模块的 CRC 和布局检查。
- p50 退化 6%，平均值不变。对前台短回收是否友好需要真机验证。
- 每次调用多访问约 7% 的 memcg，CPU 成本增加。
- 只影响全局回收的 `shrink_many()`，memcg 受限回收路径不受益。
- RFC 尚未上游评审，splice 的并发正确性需要独立审查。

## 建议

暂不提交代码 PR。下一步是在独立分支做 6.1 最小适配，完成编译、
`vmlinux.symvers` 零差异和厂商模块 CRC 闸门，再按作者复现做真机 A/B。
如果 p99 / p99.9 的改善不能覆盖 p50 和 CPU 成本，否决该优化。

## 复现与验收

- 64 个 memcg，每个反复换入换出 24 MiB anon 内存；16 个线程循环写 128K
  到 root `memory.reclaim`；每轮 120 秒；A/B/A/B/A/B 交替。
- 记录 p50 / p95 / p99 / p99.9、`>=10ms` 调用数、`shrink_one()` 调用数、
  anon refault、`pswpin` / `pswpout` 和 CPU 时间。
- 真机测试需机主授权，不刷机。
