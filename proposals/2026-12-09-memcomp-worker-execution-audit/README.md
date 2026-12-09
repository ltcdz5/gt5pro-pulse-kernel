# 软件异步执行模型审计：CPU 放置、并发预算与批处理归因

2026-12-09。关联 [#14](https://github.com/ltcdz5/gt5pro-pulse-kernel/pull/14) 和 [#15](https://github.com/ltcdz5/gt5pro-pulse-kernel/pull/15)。本文是独立研究记录，不含内核补丁，不改变默认构建、运行策略或推荐基线。

## 1. 证据边界

真机两轮各 5 GiB、Zstd、memory.reclaim ABBA：同步 554.2 MiB/s，异步 225.4 MiB/s。两轮累计 wall 18.476187/45.393998 s，requester CPU 18.223165/29.032270 s，增加 10.809105 s CPU 与 16.108706 s wall-minus-CPU。异步全局 batches=81879、payloads=2620124、pool_empty=0。全局 queue/work/wait 分别约 307/277/205 us/batch；可重叠、含其他请求，不能相加，也不是 CPU 时间。同步约 226 us/等效 batch。实际目标源码、运行二进制、调度轨迹、温度与控制器状态仍需核对。

源码基线：公开 #95 mm/memcomp.c（0003/0006/0007/0008，6886 行），厂商 mm/vmscan.c（0003/0005/0006/0007），以及同厂商分支 kernel/workqueue.c。不是 R6 完整归档。

## 2. 已确认的并发语义偏差（新增发现）

mm/memcomp.c 的 memcomp_async_init()：
```c
max_active = memcomp_comp_budget_limit(num_online_cpus(), nr);
software_wq = alloc_workqueue("memcomp-zstd", WQ_MEM_RECLAIM,
                              max_active);
```
memcomp_async_start() 使用 queue_work_on(raw_smp_processor_id(), ...)。作者注释希望为系统保留一个 CPU，但实际 6.1 bound workqueue 的 max_active 是每个 pool_workqueue（pwq）限制，并非整个 workqueue 的全局上限。

厂商 kernel/workqueue.c 的直接证据：

- L4256–4278 alloc_and_link_pwqs(): bound workqueue 对每个 possible CPU 分配/初始化独立 pwq。
- L3780–3824 pwq_adjust_max_active(): 将 wq->saved_max_active 分别赋给 pwq->max_active。
- L1455–1465 __queue_work(): bound 路径根据指定 CPU 选择 per-CPU pwq；unbound 路径使用 NUMA pwq。
- L1516–1528 __queue_work(): admission 比较的是 pwq->nr_active 与 pwq->max_active。
- L1874–1896 worker_attach_to_pool(): 正常 associated pool 的 worker 按 pool CPU 绑定；CPU hotplug/rescuer 等有例外。

因此，即使 max_active=N-1，bound 模式也不表达全局 N-1 活跃软件压缩任务限制。批次池、实际请求数、在线 CPU、调度策略仍会限制现实并行度。假设 8 CPU、池 8 批、计算出的 max_active=7，8 个 pwq 各有一个活跃 work 并不违反各自的 7 上限。该例只说明队列 admission 的语义，不证明真实设备能达到 8 路，也不证明会占满 8 个核心。WQ_MEM_RECLAIM 为回收 forward progress 提供 rescuer，并非保留独占 CPU。即使 WQ_UNBOUND，在这棵 6.1 树中也应核对 NUMA pwq 和实际 CPU mask，不能泛称全局保证；限制 worker 数也不等同于保留空闲核心，同步 context 的预算又是另一条路径。

这是可由源码证明的设计意图与实现偏差，不是本次单 memcg 大吞吐退化的已证实主因。单请求同核竞争与多请求全局预算需要分别测量。#14-0001 仍只做 placement A/B，不把 unbound 当作全局预算修复。

## 3. 已确认的其他机制

- 同核：请求者不迁核、CPU 正常 online 且未走 rescuer 时，软件 worker 与请求者可能在同一 CPU 分时，不能真正同时执行。
- 提前收割：vmscan.c memcomp_defer_room() 在 busy 完成、fill 尚不满时立即 memcomp_store_batch()，可能错过下一批压缩与上一批发布的重叠；有缩短 folio 锁定生命周期的正当目的，不是无条件 bug。#14-0006 仅为 opt-in tradeoff。
- 额外 lease：成功 memcomp_defer() 路径会 put 未执行 store 的 eager ctx；收割再次 get。实际增加的锁/预算/抽样成本未测。
- 正常 precomp 使用同一 built-in zstd_encoder_compress 接口，memcomp_prepare_payload_locked() 有有效 precomp 则 goto have_payload，不再次进入 codec；#95 双路径共用 zs_obj_write()。失败/无 precomp/同值结果失效等例外仍需实际计数。
- 跨扫描 completed progress 滞后是 #15 的独立假设；不能仅凭 withheld 即证明重复扫描，也不修改 MGLRU fairness。

宿主机制实验：两线程各执行 150 ms thread CPU time，固定同/不同逻辑 CPU，交替三轮。同核 wall=300.457/300.104/300.258 ms；不同逻辑 CPU=150.311/150.478/150.097 ms；中位数 300.258/150.311 ms。控制流模型遍历 fill 0..31 页、busy 完成/未完成、spare 可用的 64 个状态，基线断言均通过。前者不是 kernel workqueue/Zstd/手机测试，后者复制原函数但其他函数为 stub，不是生命周期/KUnit/0006 patch 验收；仅验证机制和基线分支。原始程序及日志见 #14 的 HOST-MECHANISM-TESTS.md（本轮附录）。

## 4. 优先新增四臂归因方案（设计，未实现）

| Arm | 行为 | 目标 |
|---|---|---|
| A | 原始逐 folio 同步，async_proactive=0 | 真实同步基线 |
| B | 32 页批次、同一准备/压缩结果/发布路径，由 requester inline 执行软件 batch codec，不 queue work | 分离批处理结构自身的 CPU 开销 |
| C | 当前 bound software worker | 真实异步基线 |
| D | #14-0001 unbound software worker | 单独检验 CPU 放置 |

B 必须单独实现为默认关闭的诊断候选。建议抽取共享软件压缩循环及 completion 尾部，不直接调用 work_struct callback 或伪造 pending/queue 状态。保持 owner reference、TLB flush、source/folio lifetime、提交失败、same-filled、partial-ready release/acquire、批次归还、硬件 acomp、ctx/source/预算语义；审计 inline 与 worker 的 PF_MEMALLOC/current context 差异，不能默认等价。inline 不得计入 queued worker 的 queue/wait/active counters，区分 inline CPU 和异步 worker CPU；明确失去真正重叠及 queue/wait 的语义差异。先验证正确性再看吞吐，不能用 B 代替正常异步或将它当作性能修复。A/B/C/D 保持相同工具链、配置、AFDO profile、batch size、负载和控制器状态，除各臂指定变量外不叠加 #14-0002/0006/0007、#15-0002。

- B-A：批次准备/发布、额外租约与控制流的综合差异，包含批次/缓存行为变化，不是严格单个函数开销。
- C-B：跨线程调度及真正重叠的净效应（不纯粹等同于调度开销）。
- D-C：placement 政策改变的净效应，不保证实际迁核。
- 在独立诊断轮记录 queue/start/end work ID、requester tid、CPU、sched_switch/wakeup、频率、实际同时 running 区间、worker/requester CPU、lease get/put、实际 inline/worker codec calls、precomp 命中/回退、发布失败、扫描进度；正式 throughput 轮关闭重型诊断。既有 #14-0004/0005 与 #15-0001 可分开采集，不盲叠上下文。
- 至少三组配对，交叉顺序，5 GiB 与 8/32/128 MiB、真实压缩率、并发 memcg、kswapd、前台 P95/P99、PSI、CPU/net MiB、温度/能耗。核对实际回收/池比与逐页回读校验。
- 对并发预算单独测试：多请求时记录 active worker peak、pwq、core residency、同步 ctx budget、rescuer/hotplug、前台响应；仅当确有预算冲突且有可行的 forward-progress 方案才设计全局 gate。禁止在持 folio lock/owner reference 情况下任意新增等待；不得通过强绑大核、WQ_HIGHPRI 或关闭热限制掩盖问题。

## 5. 判定与边界

若 B 近 A 而 C 慢，重点为跨线程调度/交接及重叠；若 B 已接近 C 的退化，优先查批处理本身、重复租约及扫描；若 D 实际跨核更多但无收益，不能称 CPU placement 为主因。若 D 明显恢复吞吐但 CPU/net MiB 或交互变差，也不直接默认启用。两种机制可同时存在。诊断中 10.81 s requester CPU 增量不能由排队/睡眠直接解释；还需补齐 codec call、scan、store、core frequency 等测量。既往 unbound QEMU 混合结果保留。

目前没有 R6 全树 apply/compile、KUnit、真机因果验证或新的执行代码。本文只给出可追溯代码证据、宿主实验边界、后续验收与否决条件。

源码：
- [公开 #95 移植补丁](https://github.com/ltcdz5/memcomp/tree/port/6.1-sm8650/patches/6.1)
- [厂商 workqueue.c](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635/blob/oneplus/sm8635_b_16.0.0_nord_5/kernel/workqueue.c)
- [厂商 vmscan.c](https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8635/blob/oneplus/sm8635_b_16.0.0_nord_5/mm/vmscan.c)
