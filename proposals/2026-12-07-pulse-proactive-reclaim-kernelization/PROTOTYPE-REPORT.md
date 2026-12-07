# Pulse2 主动回收内核化 Phase-2 原型报告

日期：2026-12-07

关联提案：`proposals/2026-12-07-pulse-proactive-reclaim-kernelization/`

## 1. 审核结论

PR #11 的方向和边界基本正确，但不能把“完整内核化”直接当作首个实现：

- 完整替代 Addon `pulse-reclaim --daemon` 需要内核自行完成候选扫描、前台保护、
  PSI/CPU 状态判断、memcg 生命周期和厂商策略互斥；这不是一次局部补丁能完成的。
- `memory.reclaim` 的 `MEMCG_RECLAIM_MAY_SWAP` 仍可能走到普通 swap fallback。
  当前 GT5 Pro 的 `SwapTotal=0`，因此本原型只在这个前提下验证；一旦开启真实
  swap，必须另行证明隔离，不能把 `PROACTIVE` 标志当成禁止 swap 的证明。
- 现有 Addon v1.7.0 不参与控制器所有权仲裁；原型启用前必须停止 Addon 主动回收，
  不能假设 `async_proactive` 本身就是互斥开关。
- 提案中的 `mm_vmscan_wakeup_kswapd` 事件适合作为无压力休眠的唤醒源，但不能覆盖
  所有 PSI 压力；首版原型只使用它的压力事件，不假装已经实现完整 PSI 控制器。

因此本轮只落实 Phase 2 的最小垂直切片：**内核持有事件、水位、预算、冷却、退避和
执行入口；用户态只通过 PID 注册一个待验证 memcg**。它不是完整的 Addon 替代品，
默认关闭，也不进入生产配置。

## 2. 实际实现

补丁：`0001-mm-memcomp-proactive-controller-prototype.patch`
（SHA-256 `0b88bf6f2b07f81398460bb1aebdf7b50411d2c962e7e4b01e403619b5562afc`）

- 新增 `CONFIG_MEMCOMP_PROACTIVE_CONTROLLER`，默认 `n`，依赖 `MEMCOMP && MEMCG`。
- 在 `wakeup_kswapd()` 的 kswapd 唤醒路径中调用
  `memcomp_proactive_notify()`；无压力或控制器关闭时只做一次位读取。
- 控制器使用 system workqueue，不创建独立内核线程；没有启用时不会调度周期工作。
- 通过 `/sys/kernel/mm/memcomp/proactive_*` 提供原型接口：
  - `proactive_enabled`：默认 0。
  - `proactive_owner`：当前只显示 `none` / `kernel`。
  - `proactive_state`：`disabled` / `sleeping` / `armed` / `running` /
    `cooldown` / `backoff`。
  - `proactive_target_pid`：写入 PID 注册一个 memcg；写 0 清除。
  - `proactive_kick`：仅用于原型的单次强制触发，normal 路径仍检查水位。
  - `proactive_stats`：请求、请求页、实际回收页、失败、跳过和窗口统计。
- memcg 注册使用 `get_mem_cgroup_from_mm()` 持有在线引用；工作线程每次使用
  `mem_cgroup_tryget()` 再执行，目标 offlining 后清除。
- 默认预算：单次 8 MiB，60 秒窗口最多 8 次/128 MiB；成功后 1 秒再试，
  零进展后 5 分钟退避；低水位 8%，高水位 12%。
- 实际回收调用：
  `try_to_free_mem_cgroup_pages(..., MEMCG_RECLAIM_MAY_SWAP | MEMCG_RECLAIM_PROACTIVE)`。
- 没有新增导出符号；`vmlinux.symvers` 与 #95 基线一致。

## 3. 构建结果

源码树：

`/home/builder/kwork/r70-arch-research/pulse2-r96-proactive/kernel/common`

输出：

`/home/builder/kwork/r70-arch-research/out-r96-proactive`

| 文件 | SHA-256 |
|---|---|
| `Image` | `2fb43871db55da80f16413aa795a0b62c36c8a39ea4057e17500cf85a3706eb7` |
| `.config` | `c5592c4e15add82540bb05ae186f33b2060a2d7aa94dac0c74eeeb4362fc4d95` |
| `vmlinux.symvers` | `c103c470fb6232a37e3413085c8e8e74d738cb77259dd2f27a1beed8c7a0f6c0` |

构建使用 #95 ThinLTO 配置并仅增加
`CONFIG_MEMCOMP_PROACTIVE_CONTROLLER=y`；`vmlinux.symvers` 与 #95 基线
逐字节相同。没有在正式 #95 配置中启用该选项。

## 4. 离线验证

### 4.1 普通 W1 冒烟

沿用已有 ARM64 QEMU W1 harness，zstd 混合异步：

`FILL wall_ns=6963789584 ... READBACK ... OFFLINE RESULT PASS`

只作为启动与 Memcomp 路径冒烟，不作为性能结论。

### 4.2 控制器功能测试

QEMU ARM64，512 MiB，创建 `pc` memcg 并由子进程放入约 300 MiB 匿名工作集；
通过 `proactive_target_pid` 注册子进程，开启控制器并强制触发一次：

```text
PC enabled_before=0
PC stats_len=186
requests 1
requested_pages 2048
reclaimed_pages 296
failures 0
skipped_high 1
skipped_budget 0
skipped_cooldown 0
window_actions 1
window_requested_pages 2048
window_reclaimed_pages 296
PC state_after_disable=disabled
PROACTIVE CONTROLLER PASS
```

这证明：注册、在线引用、事件/workqueue 调度、预算记账、实际回收调用和关闭回退
均已走通。`skipped_high=1` 说明常规水位没有触发，本次实际回收由 `proactive_kick`
的仅测试强制路径驱动；不能把这次结果当作系统在正常高水位下会自动回收的证据。

## 5. 尚未完成

- 没有实现内核侧候选扫描、`oom_score_adj`/前台保护、屏幕状态、PSI 或 CPU 忙闸门。
- 没有把 Addon 的候选登记和所有权仲裁接进来；当前只能手工注册一个 PID。
- 没有验证真实 swap 场景下的 fallback 隔离；本机 `SwapTotal=0` 是这次测试的前提。
- 没有真机启动、帧时间、保活、功耗、深睡和长期稳定性数据。
- 没有修改 #95 生产配置、没有发布、没有刷机。

## 6. 结论

PR #11 的研究方向继续有效，但当前成果应标记为 **Phase-2 原型**，不能标记为
“完整内核化替代”或“生产候选”。下一步若要继续，优先实现 Addon 与内核控制器的
单所有权仲裁和候选注册协议，再决定是否值得进入真机 A/B。
