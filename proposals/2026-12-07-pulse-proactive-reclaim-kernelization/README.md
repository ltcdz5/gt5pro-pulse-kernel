# Pulse2 主动回收控制器内核化研究

本 PR 仅新增候选提案，不修改内核源码，不启用优化。

- 基线：Pulse2 #91 主动回收架构与 Addon v1.7.0；不以 r93 实验改动为依赖。
- 目标：由内核原生控制器替代 Addon v1.7.0 的主动回收功能，在相同保护和有效回收水平下减少系统开销，或改善回收与交互延迟。
- 路线：部分内核化用于验证迁移风险；无需 Addon 守护进程即可运行，才算完成替代。

## 替代范围与完成条件

替代的是 `pulse-reclaim --daemon` 承担的主动回收策略，不是整个 Addon。内核须自行接收压力事件、筛选冷后台 memcg、执行前台保护和预算，并调用 #91 的主动异步回收路径。验收时停止 Addon 主动回收守护进程，禁止 Addon 常驻扫描、PSI 中继、周期登记候选或发出 `memory.reclaim` 请求；内核控制器仍应能响应新的压力与应用状态变化。一次性配置、只读状态展示以及复用系统已有的应用状态信号不算运行时依赖。

完整替代必须同时通过功能和收益验收。若 #91/ColorOS 没有足够可靠、低成本的前台保护信号，或去掉轮询的节省被内核扫描和回收开销抵消，则保留原控制器或单独评估部分内核化，不把它报告为完整替代。OSense/Nirvana 覆盖及其他 Addon 功能保持原样。

## 研究范围

本研究覆盖以下路径：

- `addon-v1.7.0/src/pulse-reclaim.c`
- Pulse2 #91 的 `memory.reclaim` 与 Memcomp 异步回收接线
- Oplus SM8650 `hybridswapd`
- Linux 6.1 的 memcg、PSI、MGLRU 和 DAMON 接口
- Addon 对 OSense/Nirvana、前台保护和旧模块互斥的处理

本阶段保持以下边界：

- 不修改 Memcomp 的压缩执行、32 页批次、8 页启动门槛、部分收割和压缩准入机制。
- 不引入磁盘换出，不启用 ZRAM 或 ZSWAP。
- 不迁移 OSense/Nirvana XML 覆盖逻辑。
- 不干预系统原有杀进程策略。
- 新控制器默认关闭。

## 当前 Addon 行为

Addon v1.7.0 的控制器每轮完成四类工作：

1. 读取 `/proc/meminfo`、`/proc/pressure/memory`、`/proc/pressure/cpu` 和屏幕亮度。
2. 遍历 `/sys/fs/cgroup/apps/uid_*`，读取 `memory.current`、`memory.stat` 和进程目录。
3. 读取 `pid_*` 对应进程的 `oom_score_adj` 和 `cmdline`，按 UID 组内最低 adj 和包名保护名单筛选。主档要求 adj ≥ 900、匿名内存 ≥ 32 MiB、inactive anon 占比 ≥ 50%、累计 anon refault 不超过匿名页数的 1/2；次档在允许的压力/屏幕条件下要求 ≥ 64 MiB、冷页占比 ≥ 70%、refault 不超过 1/8。`app_score()` 次档接受 adj ≥ 400，但现有 `scan_apps()` 已先剔除 adj < 900 的组，实际不会因此扩大范围。`workingset_activate_anon` 被采集但不参与打分；通过筛选后按匿名内存 × 冷页占比排序，主档优先。每轮最多收进 64 个合格组，这不是目录扫描次数上限。
4. 向候选 memcg 写入 `memory.reclaim`，并维护窗口预算、动作上限、UID 冷却、失败退避和统计。

v1.7.0 配置模板来自 [`reclaim.conf`](../../addon-v1.7.0/config/reclaim.conf)；模板为 `enabled=1`，程序无配置时默认 `0`，已有持久配置优先。新内核控制器与此独立，始终默认关闭。

- 单次主动作 8 MiB，次级动作 4 MiB。
- 60 秒窗口预算 128 MiB，最多 8 次；固定 8 MiB 主档请求下，动作上限先于字节预算触发。
- 低水位 8%，退出水位 28%。
- 内存 PSI some `avg60` 启动阈值 0.45%、停止阈值 0.12%；亮屏时启动阈值乘 1.5，屏幕状态未知按亮屏处理。内存 full `avg10` ≥ 0.40% 或 CPU some `avg10` ≥ 25% 时让步。PSI 百分比不能直接照抄成触发器的 stall/window 微秒参数。
- 主动作 UID 冷却 90 秒，次级动作冷却 600 秒。

守护进程无压力时每 5 秒采样，有压力时约每 1 秒尝试，无候选时等 30 秒；运行时重读配置并写状态/日志。观察到的释放量是两次 `memory.current` 之差，不等于回收归因量；低于申请量的 1/4 记为无效，主档冷却加倍，写失败冷却更长，两次连续写失败后全局退避 5 分钟。`memory.reclaim` 返回 `-EAGAIN` 也可能已经完成部分回收，不宜视为零进展。`service.sh` 和 `control.sh` 目前还写 `/sys/kernel/mm/memcomp/async_proactive`，该开关控制执行模式，不是控制器互斥开关。

## 已有内核能力

Pulse #91 已经把 cgroup v2 `memory.reclaim` 接入 Memcomp 的异步批次：

- `mm/memcontrol.c::memory_reclaim()` 解析字节目标，以 `MEMCG_RECLAIM_MAY_SWAP | MEMCG_RECLAIM_PROACTIVE` 调用既有入口；它还包含重试、最后一次 LRU drain 等文件接口语义。内置控制器不重复这层循环。
- `mm/vmscan.c::try_to_free_mem_cgroup_pages()` 为主动回收绑定
  `memcomp_deferred`。
- `memcomp_async_proactive` 控制主动回收是否使用异步批次。
- `mm/vmscan.c::try_to_free_mem_cgroup_pages()` 将目标下限取为 `SWAP_CLUSTER_MAX`，并在返回前收割剩余异步工作。返回的 `nr_reclaimed` 是回收进展（包括文件页等），不等于压缩节省的净内存，也不是扫描成本上限。

**磁盘换出门槛：** #91 的 packed writeback 有 `!sc->proactive` 等限制，不会由这个请求直接进入；但 `memcomp_fallback_swap` / `add_to_swap()` 是独立路径。只传 `PROACTIVE` 或清掉 `MAY_SWAP` 不能当作既保留匿名压缩、又禁止磁盘换出的证明；`GFP_NOIO` 也不是等价替代。首个有实际回收的原型仅在能保证执行期间不开放普通 swap 的隔离环境中验证；读取一次 swap 计数不能防并发 `swapon`。量产启用前须证明整个请求与 swap 启停互斥，或另审能够复用既有执行路径且明确拒绝普通 swap fallback 的最小隔离措施。无法证明时，内置控制器保持关闭，不改变 #91 全局策略。

这意味着内核化控制器无需重新实现压缩、回读、对象生命周期或回收执行，只需要产生受预算控制的 memcg 主动回收请求。

现有证据见：

- [Pulse2 #91 发布记录](../../RELEASE-pulse2-r91.md)、[Addon 源码（#91 发布提交）](https://github.com/ltcdz5/gt5pro-pulse-kernel/blob/39df32cb6dce87957503f482362ab77e1eb2ebd2/addon-v1.7.0/src/pulse-reclaim.c)。
- [Memcomp 6.1 的 R91 增量](https://github.com/ltcdz5/memcomp/blob/476fe17fa1fcd9467efdc55cc0fc5f4ca063da9c/patches/6.1/0007-6.1-r91-delta.patch) 与 #91 源码快照中的 `mm/memcontrol.c` / `mm/vmscan.c`；发布记录的性能数据属于旧执行路径验证，不是本方案的收益。

## Oplus hybridswapd 可借鉴机制

参考源码来自 OnePlus SM8650 vendor 分支的
`vendor/oplus/kernel/mm/hybridswap_zram/hybridswap/hybridswapd.c`。

参考提交为
`4249c2cbc58fc25590d879ab2a19f741a4aaa6c5`。

可直接借鉴的机制：

- 使用 waitqueue 和显式唤醒，空闲时不轮询。
- 按可用内存水位设置启动、停止和高水位滞回。
- 按时间窗口限制回收预算。
- 按 memcg 遍历并分配本轮回收额度。
- 空轮退避，连续没有有效回收时增加跳过间隔。
- 回收线程支持冻结和退出。
- 在 CPU 忙时停止本轮工作。

需要适配或放弃的机制：

- `free_zram_is_ok()`、swapout、zram 水位和 hybridswap 专用统计不适用于当前 Pulse。
- Oplus vendor trace hook `vh_alloc_pages_slowpath` 不能直接作为通用 6.1 依赖。
- Oplus memcg 私有字段、zram 归属和 swap 统计不能移植到 Memcomp。
- `hybridmain.c::get_next_memcg()` 遍历的是带 Oplus 私有数据的评分列表；参考其引用和提前退出处理，不移植私有字段、列表或生命周期钩子。`swapd_shrink_anon()` 调用通用入口时仅传 `MAY_SWAP`；Pulse 必须保留自己的 `PROACTIVE` 语义。
- `is_cpu_busy()` 依赖 `CONFIG_OPLUS_JANK`、`get_cpu_load()` 和固定 CPU 掩码；不把该指标当作 Addon 的 CPU PSI。该版本的窗口扣减基于已回收 MiB；Pulse 改为预扣请求量/动作次数，避免无进展时不断消耗扫描时间。

参考源码：

- [Oplus hybridswapd](https://github.com/OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_sm8650/tree/oneplus/sm8650_v_15.0.0_oneplus12/vendor/oplus/kernel/mm/hybridswap_zram/hybridswap)
- [hybridswapd.c](https://github.com/OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_sm8650/blob/4249c2cbc58fc25590d879ab2a19f741a4aaa6c5/vendor/oplus/kernel/mm/hybridswap_zram/hybridswap/hybridswapd.c)
- [hybridmain.c：分配慢路径钩子和 memcg 管理](https://github.com/OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_sm8650/blob/4249c2cbc58fc25590d879ab2a19f741a4aaa6c5/vendor/oplus/kernel/mm/hybridswap_zram/hybridswap/hybridmain.c)。署名以源码中的 Oplus 为准；`4249c2c` 是可核验的公开同步提交，不是功能首创提交。设计只借鉴机制，未复制代码。

## 其他参考与接口取舍

| 机制 | #91 可用能力与适配边界 |
| --- | --- |
| 事件 | AOSP [`lmkd.cpp`](https://android.googlesource.com/platform/system/memory/lmkd/+/9faf1f698d0442744de17652f40c46a3b518038d/lmkd.cpp) 的 PSI + `epoll` 提供成熟的用户态事件对照；只借触发方式，不借杀进程策略。内核原型先验证在现有 `mm_vmscan_wakeup_kswapd` 事件上合并唤醒，从回调只发信号，不遍历、不回收。它可能漏掉低水位以上的 PSI 压力，也可能与 kswapd 同轮竞争；先以只观测模式量出漏报与重叠，不把该事件等同 PSI。 |
| PSI | #91 启用 `CONFIG_PSI`。`psi_system` 与 `psi_trigger_create()`/`psi_trigger_destroy()` 已存在；6.1 触发器管理内部轮询工作并通过 `event_wait` 提供 file/poll 语义，不是可直接注册的内核 notifier。若事件覆盖不足，先用用户态 `poll(POLLPRI)` 中继；只有测出中继成本值得消除时，再单独审内部订阅和解绑，不新增导出、不裸读 PSI 私有字段。CPU some 和内存 full 必须有可核验单位与新鲜度；闸门缺数据时不启动，而不是默认零压力。 |
| 水位与预算 | 用 `si_mem_available()` 与总页数按需采样、定点计算；仅在事件和有界重检查时读取，与 zone 水位区分。参考 SeongJae Park 的 [DAMON_RECLAIM 原始提交](https://github.com/torvalds/linux/commit/43b0536cb4710e7bb591edfda7e68a1c327a3409)：水位滞回、时间/字节配额和尝试量分开。#91 未启用 DAMON；它基于物理地址区域采样，且水位有周期检查，不引入 kdamond 或 `DAMOS_PAGEOUT`。 |
| memcg / MGLRU | `memcg_page_state()`、memcg 事件统计可替代解析 `memory.stat`；统计并非实时，避免每个候选强刷 rstat，可在必要时按轮限速。#91 的 MGLRU 继续在现有回收器里挑页；`inactive_anon`、累计 refault 和 LRU 代际都不是前后台身份。首版不读私有代际数组、不主动推进 generation。 |
| 任务优先级 | 以后可在受控进程上下文用 `css_task_iter_*()` 遍历登记子树，按 #91 任务/RCU 生命周期读取 `task->signal->oom_score_adj`，仅用低 adj 否决候选；包含子组，遇到扫描上限、状态未知或混合身份即跳过。nice/调度优先级不能替代 Android 应用优先级。不解析 kernel cmdline 或用 `comm` 猜包名。 |

## ColorOS 共存边界

[`osense.awk`](../../addon-v1.7.0/osense.awk) 改写 swap、动态 zram、cMem、资源释放及相机阈值；[`nirvana.awk`](../../addon-v1.7.0/nirvana.awk) 调整温控和预期后台数量。这些只能证明 Addon 的覆盖意图，不能证明 RMX3888 当期固件上 OSense、Nirvana、hybridswapd 或 LMKD 哪个在运行、是否操作同一组。另一个机型的厂商源码也不能补足这项证据。

原型启用前先做只读基线：分屏/切前台、灭屏、相机和高内存压力下，对齐 kswapd/direct reclaim、memcg reclaim、厂商线程/服务、swap I/O 与杀进程事件；记录 XML 覆盖生效状态，区分系统原有回收、厂商回收和杀进程。若发现同一目标重叠、厂商来源无法归因或交互阶段有争用，保持观察态或让步，不停止厂商服务、不写 XML、不接管 LMKD，也不假定互斥锁能约束第三方回收请求。

## 方案比较

### 方案 A：完整内核化

内核直接遍历应用 memcg，读取 memcg 页面状态和进程优先级，识别冷后台对象，再独立调用主动回收。

优点：

- 用户态不再遍历 procfs、sysfs 和 cgroup 文件。
- PSI、MGLRU、memcg 状态可以在同一回收上下文中读取。

风险：

- 前台切换、进程退出和 memcg 销毁需要完整的引用和生命周期协议。
- `css_task_iter` 扫描会把进程遍历成本带入内核回收路径。
- Android 的前台保护、厂商保护名单和 `oom_score_adj` 语义不等价。
- 控制器可能与 ColorOS 的回收线程、LMKD 和 Addon 同时操作同一 memcg。

这是最终交付形态，不作为首个原型的实现范围。

### 方案 B：部分内核化

内核负责事件唤醒、PSI/水位判断、预算、冷却、退避、回收调用和统计。Addon 负责把应用身份、前台保护和候选 memcg 状态登记到内核。

优点：

- 直接复用 `memory.reclaim` 和现有 Memcomp 主动异步路径。
- 保留 Addon 当前已经验证的应用保护逻辑。
- 无压力时由 waitqueue、延迟工作或内核压力通知休眠。
- 用户态只处理低频生命周期事件，不再进行周期性全量扫描。

风险：

- 需要一个稳定的 memcg 注册和注销接口。
- 前台切换事件仍需要 Android 用户态或现有系统钩子提供。
- 需要设计 Addon 与内置控制器的唯一所有权。

这是推荐的中间原型。只要内核仍依赖 Addon 持续上报候选或保护状态，就不满足替代验收。

### 方案 C：只内核化事件触发

保留用户态候选扫描，把 1 秒/5 秒轮询改为 PSI 或内核压力事件唤醒。

优点：

- 改动最小，生命周期风险最低。
- 可以先测量轮询开销和事件触发频率。

局限：

- procfs、sysfs 和 cgroup 遍历仍然存在。
- 回收预算和候选选择仍受用户态调度影响。

这是最适合做验证闸门的预备方案。

## 推荐目标架构

控制器位于 Memcomp 的主动回收边界内，编译选项与运行开关均默认关闭。原型可以使用已登记候选；最终版必须在内核内完成候选筛选和保护复核，且不依赖 Addon 的运行时输入。控制器只拥有以下职责：

1. 接收内核压力事件或显式唤醒。
2. 检查 PSI、水位、CPU 压力和屏幕状态。
3. 对应用子树做有界筛选；只处理能可靠判为冷后台且未受保护的在线 memcg。身份不明、保护信号过期或同组有前台进程时跳过。
4. 应用单次回收量、窗口预算、动作上限、冷却和失败退避。
5. 调用现有的 `try_to_free_mem_cgroup_pages()` 主动回收入口。
6. 记录请求量、实际回收量、失败次数、跳过原因和退避状态。

控制器不直接操作 zsmalloc，不直接实现压缩，不直接改变 MGLRU 的代际策略。

推荐的控制流如下：

```text
内核压力事件
    |
    v
proactive controller waitqueue
    |
    +-- disabled / no owner ----------> sleep
    |
    +-- CPU busy / PSI below stop -----> cooldown or sleep
    |
    +-- budget exhausted --------------> next window
    |
    v
bounded memcg candidate selection (registered targets in prototype only)
    |
    +-- foreground/protected ----------> skip
    +-- destroyed/offline --------------> remove by css lifetime
    |
    v
try_to_free_mem_cgroup_pages(..., MEMCG_RECLAIM_PROACTIVE)
    |
    v
existing Memcomp async deferred path
```

## 接口和互斥设计

第一阶段只需要一个内核控制器状态目录，建议放在
`/sys/kernel/mm/memcomp/proactive_controller/`：

- `enabled`：运行时总开关，默认 `0`。
- `owner`：`none`、`addon` 或 `kernel`，只允许一个控制器持有。
- `state`：sleeping、armed、running、cooldown、backoff。
- `stats`：动作、请求、实际回收、失败、跳过和退避统计。
- 候选注册仅供原型使用，先不承诺长期 ABI；最终版不要求 Addon 登记应用。

互斥规则：

- `owner` 只用于观测。兼容版 Addon 和内置控制器须通过同一仲裁点原子取得执行权；切换时先拒绝旧方的新请求，等在途请求结束后再把执行权交给新方。不能用读状态后启动代替互斥。
- 未适配的 v1.7.0 不参与仲裁。原型切换前必须明确停用其主动回收、确认在途请求结束且不会自动拉起；无法确认时不启用内置控制器。保留 Addon 的其他功能，不全局禁止 `memory.reclaim`。
- `async_proactive` 是执行模式，不是所有权开关。切换后由当前控制方负责保持所需异步设置，避免旧 Addon 停止时关掉新控制器依赖的执行模式。
- `enabled=0` 时不创建周期性工作，不唤醒回收线程。

## 生命周期和锁风险

必须在实现前解决：

- memcg 注册时取得在线引用，注销时等待当前回收退出。
- 控制器只保存 `struct mem_cgroup` 引用或稳定的 css 引用，不保存目录路径。
- memcg 销毁期间禁止新的回收请求。
- 候选入选后、每次调用回收入口前重新检查在线和前台/保护状态。收到前台变化后不再发起新请求；已进入的回收调用不能承诺即时撤销，用有界请求限制暴露窗口，并在实验中测量切前台后的尾延迟。
- 回收动作不能持有候选列表锁进入 `try_to_free_mem_cgroup_pages()`。
- 统计使用原子或 per-cpu 累积，避免和回收路径争用大锁。
- 关闭控制器时先阻止新唤醒，再 flush 工作，最后释放候选引用。

## 分阶段实施

### Phase 0：研究和接口冻结

本 PR 交付当前设计、来源、边界和验证门槛。

验收：

- 明确控制器所有权。
- 明确 memcg 注册、注销和前台状态更新协议。
- 明确事件源和无压力休眠条件。
- 明确不改 Memcomp 核心执行架构。

### Phase 1：事件与控制器骨架

只增加默认关闭的 waitqueue、状态机、所有权和统计，不执行回收。

验收：

- 默认配置下无新增周期性唤醒。
- enable/disable、owner 竞争、停止和销毁无泄漏。
- KUnit 覆盖状态转换和重复启停。

### Phase 2：复用已有主动回收入口

接入已登记 memcg，调用现有 `try_to_free_mem_cgroup_pages()`，保持
`MEMCG_RECLAIM_PROACTIVE` 和 `memcomp_async_proactive` 语义。

验收：

- 压出和回读数据一致。
- `vmlinux.symvers` 无新增或消失导出。
- 厂商模块 CRC 无不符。
- 内置关闭时现有 `memory.reclaim` 行为不变。

### Phase 3：候选状态和事件接入

先让 Addon 登记前台保护、冷后台候选和生命周期变化。稳定后再评估是否由内核读取
memcg 页面状态和进程优先级。

验收：

- 前台切换不会被继续回收。
- memcg 销毁不会触发 use-after-free 或幽灵回收。
- Addon 与内置控制器互斥。
- procfs/sysfs 扫描次数明显下降且无回收尾延迟回归。

### Phase 4：验证内核独立替代

确认现有系统信号能够覆盖应用启动、前后台切换、组内混合身份和退出，再把候选选择切到内核。关闭 Addon 主动回收组件后，验证长时间运行无需候选登记或用户态事件中继。保护边界无法达到对照水平，或下述收益验收未通过，则不切换默认路径。

## 验证方法

用同一 #91 执行路径、异步开关、设备配置、厂商策略与负载做三组对照；只切换主动回收控制方：

| 对照 | 内核控制器 | Addon 主动回收 | 用途 |
| --- | --- | --- | --- |
| A：现状 | 关闭 | 开启 | 衡量实际替代收益 |
| B：原生 | 开启 | 停止且不拉起 | 验证独立运行、保护和性价比 |
| C：空白 | 关闭 | 停止且不拉起 | 识别背景噪声，核对关闭态没有新增周期唤醒 |

各组覆盖无压力闲置、稳定压力、前台切换与突发高压；采用多轮交错顺序，先定回收效果和尾延迟的容许范围。以有效回收进展、压缩池增长后的净内存变化以及数据回读验证效果可比，不能拿请求字节数或 `memory.current` 单独证明等效。**B 相对 A 须在有效回收与保护不退化的前提下，可重复地降低总 CPU 时间／唤醒等开销，或改善回收／交互延迟；差异须超过对照噪声。** 不能仅凭用户态 CPU 降了就通过，须计入内核控制器、回收线程和压缩 worker 的 CPU 开销。

记录以下指标：

- 默认关闭时的 CPU 唤醒次数和控制器线程睡眠时间。
- 主动回收请求量、实际释放量、失败率和无效轮次。
- PSI some/full、Memory PSI、direct reclaim 和 `timing_zs_ns`。
- memcg 回收尾延迟、应用切前台后的回读延迟。
- memcg 创建、销毁、前台切换和控制器启停压力。
- KUnit、增量编译、`vmlinux.symvers`、导出符号和厂商模块 CRC。
- 真机启动、回读、前后台切换、相机和高压场景。

效果结论只在真机 A/B 和稳定压力数据完成后给出。QEMU 或单次离线运行只作为机制验证。

## 风险结论

最终交付以 Addon 主动回收守护进程退出后，内核仍能安全、独立且更省资源或更快地回收为准。部分内核化只用来验证事件覆盖、回收入口与生命周期；如果应用保护或收益无法达标，就保持原路径，不强行替换。

## 原型落实状态

本提案已附带一个默认关闭的 Phase-2 原型，详见
[PROTOTYPE-REPORT.md](./PROTOTYPE-REPORT.md) 和
[0001-mm-memcomp-proactive-controller-prototype.patch](./0001-mm-memcomp-proactive-controller-prototype.patch)。

原型只实现单 memcg 注册、kswapd 唤醒事件、水位检查、预算/冷却/退避和现有主动异步
回收入口的复用。它没有实现内核侧候选扫描、前台保护、PSI/CPU 闸门或 Addon
所有权仲裁，因此不能标记为完整替代或生产候选。离线 QEMU 已实际触发一次回收：
请求 2048 页，回收 296 页，失败 0；详细限制以原型报告为准。

## 来源

- `ltcdz5/gt5pro-pulse-kernel` 的 `addon-v1.7.0/src/pulse-reclaim.c`
- `ltcdz5/gt5pro-pulse-kernel` 的 `RELEASE-pulse2-r91.md`
- `ltcdz5/memcomp` 的 `port/6.1-sm8650` 分支和 `PORTING-6.1.md`
- [Oplus hybridswapd 参考目录](https://github.com/OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_sm8650/tree/oneplus/sm8650_v_15.0.0_oneplus12/vendor/oplus/kernel/mm/hybridswap_zram/hybridswap)
- [Linux cgroup v2 memory.reclaim](https://www.kernel.org/doc/html/v6.1/admin-guide/cgroup-v2.html)
- [Linux PSI](https://www.kernel.org/doc/html/v6.1/accounting/psi.html)
- [Linux DAMON reclaim](https://www.kernel.org/doc/html/v6.1/admin-guide/mm/damon/reclaim.html)
