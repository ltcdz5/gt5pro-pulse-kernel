# 第二轮源码审计：重复租约和回收进度

2026-12-09。基线：OnePlusOSS android_kernel_common_oneplus_sm8635 的 oneplus/sm8635_b_16.0.0_nord_5 分支 mm/vmscan.c，加独立移植仓库 0003、0005、0006、0007 补丁。全部 vmscan hunks 逐行匹配，得到 #95 的 9976 行（含末尾空行）。R6 的完整归档未核对。以下为独立候选，不进入发布构建链。

## A. 每个被延迟的 folio 重复获得同步压缩上下文

源码证据（重建的 #95 vmscan.c 行号）：

- L2593–2602: reserve 成功后 memcomp_defer_room，再无条件 memcomp_reclaim_ctx_get()；这是原有同步 store 的上下文租约。
- L2775–2780: memcomp_defer() 成功后马上 memcomp_reclaim_ctx_put() 并 continue，未用该租约执行压缩或 store。
- L1986–2008: 收割 memcomp_store_deferred() 又 memcomp_reclaim_ctx_get()，并由 memcomp_store_after_unmap_index() 进入真正 store；软件 worker 使用自身独立的 encoder 上下文。
- mm/memcomp.c: get/put 涉及共享上下文位图和 spinlock、ctx mutex、后台预算/等待者状态、可能的计时抽样/统计。不是普通指针获取。

5 GiB / 4 KiB = 1,310,720 页。若绝大多数都是 order-0 且进入异步批次，每轮约有同数量级的额外获取+归还；两轮约 262 万对。实际 folio 数和租约统计尚未采集，不能把页数当精确租约次数。与仅等待 worker 不同，这项操作确实增加了请求线程工作；但不能认定其解释了 CPU +59% 的全部或大部分。

### 候选 0002：延迟获取上下文

[0002-mm-memcomp-opt-in-late-proactive-ctx.patch](0002-mm-memcomp-opt-in-late-proactive-ctx.patch)

启动参数 memcomp.async_late_ctx=1（默认关闭）。仅对 PROACTIVE、persistent、已有 fill batch、容量和 source/target 匹配且当前允许 defer 的 folio 跳过 pre-unmap 租约。第一批尚未拥有 fill 的情况以及 direct、kswapd、超大 folio 保持原策略。两处 inline store fallback 在缺少租约时先获取，失败则走既有 post-unmap rollback/activate；收割的 get 失败直接 rollback，不向要求非空 ctx 的 store helper 传 NULL。后者防御性检查在开关关闭时也生效，并可能影响失败尝试的 debug 计数。

保留 precheck、reserve、TLB flush、pin/map 检查、上下文预算、store 释放语义和所有 worker 完成约束。不延长 lease 持有时间、不跨 folio 共享租约。不承诺行为完全等价：若原 eager get 失败，原路径可在 unmap 前尝试普通 swap；实验路径若后续 lease 失败，则在 unmap 后 rollback/activate。必须专项覆盖有 swap/无 swap、资源紧张与失败注入，并确认没有遗留 token、锁或数据损坏。

建议先独立比较 0002=0/1，0001 的 WQ_UNBOUND 保持关闭；记录请求线程 CPU/实际净 MiB、ctx 获取/归还次数、ctx waits/budget miss、压出比、完整性、前台延迟。若没有可重复改善或错误回退变多则否决。需要先做 KUnit 及 QEMU，包括 sync fallback、unmap 失败、ctx get 失败、运行中 async_proactive 切换、同/异 memcg、32页满批和尾批、THP、无 swap 和有 swap。再与 0001 做 2x2 交叉验证，不先叠加归因。

## B. 部分收割后 busy.nr_pages 仍为原始批次页数

memcomp_harvest_ready() 按 ready prefix 移除 folio 并调用 memcomp_store_deferred()；成功时 d->nr_reclaimed 增加，但 busy.nr_pages 未减。L3071–3073 的目标判断把 nr_reclaimed + fill.nr_pages + busy.nr_pages 相加，于是部分收割成功的页同时出现在 completed 和 busy；失败并移除的页也仍留在 pending 估算。例：32页 busy、收割16页且成功，真实 outstanding=16，现有判断却用 completed 16 + busy 32 = 48；本批贡献高估16。最大误差不超过该 busy 批次原始容量（当前32页）。这是目标收割估算错误，不代表错误释放了 resident 页或伪造最终 nr_reclaimed，也不足以解释持续5 GiB吞吐退化。

[0003-mm-memcomp-account-only-outstanding-busy-pages.patch](0003-mm-memcomp-account-only-outstanding-busy-pages.patch) 在部分收割移除 folio 时同步扣减其 nr_pages（不论后续 store 成败，因为它已离开 busy list）；最终 store_batch 仍清零。公开补丁中其他 busy.nr_pages 使用处为赋值和目标检查，未发现依赖原始页数的用途。应用到 R6 前再核对所有引用。测试 32页 batch 中成功/失败/全部收割，检查 outstanding 与 folio list 页数一致，target 仅在应有时 drain，最终实际回收量不虚报。此补丁无启动开关，仅应用于独立候选树；单独测试，勿与性能补丁同时比较。

## C. 持久批次延迟报告已完成回收量（进一步定位，暂不改）

L3063–3084：persistent 时直到估算满足整个 request 才把 d->nr_reclaimed 汇入 shrink_folio_list 的返回值；此前已发布、释放的页可能对外层 sc->nr_reclaimed 不可见。do_try_to_free_pages() 使用 sc->nr_reclaimed 达标判断/priority，MGLRU evict_folios() 按 shrink_folio_list 返回值更新 sc 和 PGSTEAL。延迟报告可能导致额外扫描、优先级升级、统计归属偏差；跨 lruvec / memcg 的延迟批次使直接修改每轮报告有归属风险。厂商 get_nr_to_reclaim() 对非 global reclaim 返回 -1（为公平性不提前中止 MGLRU 扫描），因此不能简单声称改变 MGLRU should_abort_scan 就会解决主动回收。需要采集每次 shrink_folio_list 的实际提交/释放/已报告/扫描量、priority、LRU 类型与 memcg 归属，确认是否是主要原因。测试有背景文件页与多个 memcg。不要把 pending 算作已释放；先不改跨扫描报告机制。

## D. 其余明确存在但未归因的路径

- memcomp_submit_deferred() 的额外遍历、same-filled 检查/SG 初始化，以及 worker 重新映射源页；压缩本身并没有在成功 precomp 路径再次执行。不能为省映射而跳过必要的 TLB 同步。
- memcomp_async_give() 在 completion 后仍 flush_work()，因为 completion 在 worker 返回前发布；不可直接删除，否则批次复用存在并发正确性风险。可用 workqueue trace 估算实际 flush 尾延迟。
- partial harvest 的 per-folio ready prefix 检查、release/acquire 与共享统计、跨核缓存线传递是 profile 候选，不能以直接关闭为生产修复。

## 验证边界

已从厂商公开 vmscan.c 与公开移植补丁逐 hunk 重建；两个候选的所有替换点唯一匹配，正向替换与逆向恢复逐行一致。未执行完整树 git apply、编译、KUnit、QEMU 或真机测试。以上与 0001 同属 Draft PR #14 的独立候选，保持生产 main 原样。

源码：
- https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635/blob/oneplus/sm8635_b_16.0.0_nord_5/mm/vmscan.c
- https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635/blob/oneplus/sm8635_b_16.0.0_nord_5/mm/memcontrol.c
- https://github.com/ltcdz5/memcomp/tree/port/6.1-sm8650/patches/6.1
