# Memcomp 软件异步同 CPU 争用：真机回收退化与候选补丁

日期：2026-12-09。状态：**源码确认的 CPU 放置限制，根因尚未实测确认；实验补丁，默认关闭。**

## 1. 真机证据

GT5 Pro 的用户提供 v4 ABBA 测试日志：相同 memory.reclaim 入口、Zstd、5120 MiB 匿名工作集，每页 1024 字节独特数据，20 s 轮间冷却。仅切换 async_proactive，保持其他设置不变。测试内核具体 uname、温度、频率、控制器停用状态未随日志提供，不能断言精确运行环境；全局计数含后台活动。

| 指标 | 同步 | 混合异步 |
| --- | ---: | ---: |
| 加权回收 MiB/s | 554.2 | 225.4 |
| 回收 wall s（两轮合计） | 18.476 | 45.394 |
| 请求线程 CPU s（两轮合计） | 18.223 | 29.032 |
| 实际压出 MiB（两轮合计） | 10239.972 | 10235.027 |
| 回读 MiB/s | 1357.1 | 1088.3 |
| 平均增量池比 | 3.746 | 3.7445 |
| 全量回读校验 | PASS / PASS | PASS / PASS |

异步全局增量：81879 batches、2620124 payloads、pool_empty=0；
queue 25.117765697 s、work 22.703949761 s、wait 16.785056217 s，平均每批约 307、277、205 us。
这些是累计经过时间，可能重叠，不是 CPU 时间，不得相加作关键路径。同步第一轮也有 46 个全局异步批次，证明计数存在背景干扰。请求线程 CPU 时间增加约 59%，不能由睡眠等待单独解释。

## 2. 已确认的具体代码限制

审计基线为 ltcdz5/memcomp 的 port/6.1-sm8650 公开补丁 0003、0006、0007、0008 顺序重建的 #95 mm/memcomp.c（6886 行）；0004/0005 不涉及该文件。不是对 R6 完整源码归档或手机正在运行的二进制的独立复核。

- mm/memcomp.c: memcomp_async_init() 以 WQ_MEM_RECLAIM 创建 memcomp-zstd，**未设置 WQ_UNBOUND**。这意味着正常 worker pool 为 CPU-bound；WQ_MEM_RECLAIM 保留回收场景的 rescuer，不意味着可以自动在其他 CPU 并行运行。
- mm/memcomp.c: memcomp_async_start() 明确调用 queue_work_on(raw_smp_processor_id(), ...)。因此正常在线 CPU 路径将 work 提交到发起回收的 CPU 所属 bound pool。若请求线程没有迁移，worker 与其在同一 CPU 分时运行，而不是在不同核心重叠执行。CPU hotplug、rescuer 和任务迁移是例外；必须通过调度轨迹观察实际行为。
- mm/vmscan.c: memcomp_submit_deferred() 先提交 fill，随后收割/等待 busy；memcomp_defer_room() 在 busy 完成时立即收割。即便逻辑上有两个批次，同 CPU 放置仍可能限制实际重叠；仅将 queue_work_on 换成 queue_work 而保留 bound workqueue 不解决问题。
- memcomp_store_deferred() 仍逐 folio 获取压缩上下文并发布对象；memcomp_harvest_ready() 在页扫描循环内检查 ready prefix，memcomp_async_submit() 为每页建立请求。它们是下一轮 CPU profile 候选，不能凭现有 wall 计数断言哪一项为主要成本。不移除任何上下文租约、TLB flush、完成等待或生命周期检查。
- pool_empty=0 且批次近满，当前没有支持扩大池或改动批次大小的证据。批次满不等于压缩并行充分。

因此已证实的是 CPU 放置限制，不是已经证实的真机根因。先前公开 PORTING-6.1.md 记录 WQ_UNBOUND 重复实验方向不一致，本提案不推翻该负结果，不默认启用。

## 3. 实际代码候选

[0001-mm-memcomp-opt-in-unbound-software-async.patch](0001-mm-memcomp-opt-in-unbound-software-async.patch)

增加只读启动选择 memcomp.async_unbound=0/1，默认 0。开启时软件 Zstd workqueue 增加 WQ_UNBOUND，并将 queue_work_on 的目标设为 WORK_CPU_UNBOUND，允许调度器从可用 unbound CPU 池选择 CPU。启动日志区分 zstd workqueue 与 zstd unbound workqueue。硬件 acomp 路径、算法、批次大小、压缩准入、回收 source 分流、引用计数、完成/回退、直接回收和缺页解压路径均不修改。

WQ_UNBOUND 不是强制跨核或绑大核；受 CPU mask、调度、厂商策略影响。6.1 的 max_active 解释对 bound/unbound 不同，保留原数值不等于保留全局并发语义。池容量与请求者双批次机制不变，但应验证多 memcg 竞争、kswapd、内存紧张时 rescuer 及 CPU hotplug；不能据此承诺功耗改善。

## 4. 应用与验收

在独立 #95/R6 候选树执行（不要把补丁再次应用到已经包含它的源码）：

```sh
git apply --check /path/to/0001-mm-memcomp-opt-in-unbound-software-async.patch
git apply /path/to/0001-mm-memcomp-opt-in-unbound-software-async.patch
```

R6 必须先核对对应三个函数与启动变量的实际前像；若不匹配，审查差异，不强行应用。首次构建优先 ThinLTO，保持相同配置/编译器，或固定相同 AFDO profile；检查 KMI CRC/符号、KUnit（async prefix、lifecycle、回退）、QEMU 启动及逐页回读。

真机同一候选二进制，分别启动 memcomp.async_unbound=0 和 =1（确认 /proc/cmdline 及 dmesg 的 workqueue 模式），保持 async_enabled=1、async_proactive=1；保留同步基准。先暂停独立主动控制器，固定环境、温度、频率策略、工作集，按交叉顺序至少三对测试 5 GiB，以及 8/32/128 MiB、小批量日用场景、双 memcg 和 kswapd 压力。记录 CPU 时间/净 MiB、wall、前台 P95/P99、PSI、压出/回读、池比、温度。不要用纯合成吞吐决定日用默认。

单独诊断轮采集 tracefs/Perfetto 的 workqueue_queue_work、workqueue_execute_start/end、sched_switch、sched_wakeup、cpu_frequency（若该树支持）；过滤 memcomp_async_software_work 并按 work 指针匹配 queue/start/end；结合回收线程 tid 及 CPU，计算同 CPU 比例、实际同时运行区间、worker CPU 时间和运行频率。trace 有额外开销，单独采样短窗口，正式吞吐轮关闭 trace。必要时用 simpleperf/perf 归因 memcomp_store_deferred、memcomp_async_submit、memcomp_harvest_ready、zs_obj_write、上下文租约；不要将累计 ns 当 CPU 时间。

如 unbound 对 5 GiB 有改善但小回收/并发/前台退化，保留现状，不切换默认。若实际跨 CPU 增加而吞吐与 CPU 成本无改善，否决放置假设，转向提交与发布开销。若全部有利且正确性回归通过，再讨论是否按 source 或批次规模限定策略。不要提前加大批次、扩大池或引入新状态机。

## 5. 本 PR 验证范围

按公开补丁精确上下文重建 #95 mm/memcomp.c；候选四个替换点各唯一，正向替换及逆向恢复逐行一致。未使用完整内核树运行 git apply、编译、KUnit、QEMU 或真机；尚无 R6 完整源码及本次测试的精确 build ID。该补丁仅存于 proposals，不进入默认构建链。此为具体代码候选 PR，不宣称修复已验证。

源码来源：
- https://github.com/ltcdz5/memcomp/tree/port/6.1-sm8650/patches/6.1
- https://github.com/ltcdz5/memcomp/blob/port/6.1-sm8650/PORTING-6.1.md


## 扩展补丁集

完整七份独立候选及诊断工具、适配与验收顺序见 [PATCHSET.md](PATCHSET.md)。后续发现见 [FOLLOWUP-AUDIT.md](FOLLOWUP-AUDIT.md) 与 [CPU-ACCOUNTING-AUDIT.md](CPU-ACCOUNTING-AUDIT.md)。不要将编号当作直接叠加的生产补丁顺序。

## 执行模型专项复核

见 [#16](https://github.com/ltcdz5/gt5pro-pulse-kernel/pull/16)：厂商 bound workqueue 的 max_active 是 per-pwq 而非全局 CPU 预算；同核与提前收割的宿主机制检查见 [HOST-MECHANISM-TESTS.md](HOST-MECHANISM-TESTS.md)。0005 增加实际 eager lease、未使用 lease 释放及提前收割机会统计，仍未执行内核编译或手机因果验证。
