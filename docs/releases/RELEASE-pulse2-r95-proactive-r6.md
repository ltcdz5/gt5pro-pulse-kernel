# Pulse2 #95 主动回收原生化 R6 实验双版本

适用于已解锁的真我 GT5 Pro（RMX3888 / SM8650），面向 ColorOS 17 `.120(CN01)` 测试。该版是独立实验 Pre-release，不替代现有 #95，不改变 README 的推荐基线。

## 两个对照版本

- **AFDO 版**：`#95-afdo-proactive-r6-test`。继续使用已公开的抖音低权重 AutoFDO profile（`kernel-r95-douyin-lowweight.afdo`，抖音训练计数占比 13.7188%），本次没有新增训练数据。已真机刷入 `boot_a` 并启动验证。
- **非 AFDO 对照版**：`#95-nonafdo-proactive-r6-test`。与 AFDO 版使用同一 R6 源码、同一 `.config` 和同一工具链，只关闭 `CONFIG_AUTOFDO_CLANG`，不加载 AutoFDO profile。仅完成构建与 QEMU 验证，未刷入手机。

两版都启用 `CONFIG_MEMCOMP_PROACTIVE_CONTROLLER=y`。相对于上一个公开测试版，新增的是内核原生主动回收控制面，不是新的抖音采样。

## 内核原生主动回收

- 内核从 `/sys/fs/cgroup/apps/uid_*` 自动选择冷后台 memcg，单次请求 8 MiB，60 秒窗口最多 8 次或 128 MiB。
- `memory.reclaim`/kswapd 压力事件走 `memcomp_proactive_notify()`；无独立事件时保留 5 秒轮询。
- high-water 28%、low-water 8%；PSI memory some60 启动/停止阈值 0.45/0.12；CPU some avg10 25%、memory full avg10 0.4% 闸门。
- 目标必须在整棵 memcg 子树的 `oom_score_adj >= 900` 时才会被选中；后台保护是检查-回收协作，不是原子隔离。
- `proactive_owner` 区分 `none/kernel/addon`，内核与 Addon 不并行持有主动回收控制面。

## 测试数据与量化对比

以下数据用于说明控制面开销和功能等价性，不代表流畅度、帧时间或整机耗电收益。

### ARM64 QEMU 低负载 A/B/C

4 vCPU / 512 MiB，A=Addon daemon、B=内核控制、C=双方关闭，组间独立冷启动。

| 指标 | A：Addon daemon | B：内核控制 | C：全部关闭 |
|---|---:|---:|---:|
| 无独立事件全局压力后台 `pgsteal` | 2,048 页 | 2,048 页 | 0 |
| 首次完成耗时 | 5,426 ms | 5,636 ms | — |
| 24 秒空闲控制面 CPU | 9.10 ms | 80.7 µs | 0 |
| 24 秒空闲 worker/扫描次数 | 0（daemon 约 5 秒扫描） | 4 | 0 |

- B 与 A 后台回收页数相同（2,048 页），首次完成耗时相差 +210 ms（约 +3.9%）。
- 24 秒空闲控制面 CPU：B 比 A 低约 99.1%。
- 口径说明：Addon 使用 daemon `utime+stime`，内核使用 proactive worker 运行时间，两者不是完全同一层级，不能直接外推整机功耗。

### RMX3888 真机 60 秒空载对照

| 指标 | A：Addon daemon | B：内核控制 | C：全部关闭 |
|---|---:|---:|---:|
| 控制面 CPU（60 秒增量） | 20 ms（`utime+stime` +2 tick） | 0.254 ms（`worker_cpu_ns` +253,698 ns） | 0 |
| 扫描/工作执行增量 | `scans` +12 | `work_runs` +15 | 0 |
| 主动回收请求 / 实际回收页 | 0 / 0 | 0 / 0 | 0 / 0 |

- 该窗口 MemAvailable 保持约 42%–53%，高于 28% high-water，三组均未触发实际回收；因此这里只比较控制面开销，不能当作真实回收收益。
- 空载控制面 CPU：内核控制比 Addon daemon 低约 98.7%。

### WebUI 自动化

- `node --check webroot/app.js` 通过；`node tests/webui.cjs` 通过。
- 390px 与 320px 截图检查通过，无横向溢出；图例、增量、复制日志、作者链接和底栏风险提示均有自动化断言覆盖。

## Addon 1.8.1

- 延续 `backend=auto`：检测到可写 `proactive_owner/proactive_enabled/proactive_target_pid` 时使用内核控制面，旧内核自动回退 Addon daemon。
- 保留 owner claim/release、重复 daemon 锁、冲突拒绝、停止和卸载释放；`control.sh status` 将内核 `proactive_stats` 映射为面板需要的统计字段。
- WebUI 更新：控制方式明确显示“内核控制/模块控制”；回收趋势图图例独立成四行并标注图形与单位，柱状值改为相邻采样增量，图头显示累计动作；回收日志增加一键复制；About 中内核版本从设备 `uname -v` 动态读取，内核与附加模块分行显示，GitHub 与酷安作者信息改为可点击链接；风险提示移到底栏。
- WebUI 自动化测试通过（`node tests/webui.cjs`），并完成 390px / 320px 截图检查。

## 两版附件对应关系

| 附件 | AFDO 版 | 非 AFDO 版 |
|---|---|---|
| Image | `Image.r95-afdo-proactive-r6` | `Image.r95-nonafdo-proactive-r6` |
| 完整 boot | `boot-pulse2-r95-afdo-proactive-r6-full.img` | `boot-pulse2-r95-nonafdo-proactive-r6-full.img` |
| 临时 boot | `boot-pulse2-r95-afdo-proactive-r6-small.img` | `boot-pulse2-r95-nonafdo-proactive-r6-small.img` |
| AK3 安装包 | `Pulse2-AK3-RMX3888-17.0.0.120-95-afdo-proactive-r6.zip` | `Pulse2-AK3-RMX3888-17.0.0.120-95-nonafdo-proactive-r6.zip` |
| 最终配置 | `config.r95-afdo-proactive-r6` | `config.r95-nonafdo-proactive-r6` |
| 符号表 | `vmlinux.symvers-r95-afdo-proactive-r6` | `vmlinux.symvers-r95-nonafdo-proactive-r6` |
| 源码归档 | `pulse2-r95-afdo-proactive-r6-source.tar.gz` | `pulse2-r95-nonafdo-proactive-r6-source.tar.gz` |

两版源码归档都包含同一 R6 内核源码、`native-final-r95.patch` 和两份构建脚本；AFDO 包额外包含对应 `.config`、`kernel-r95-douyin-lowweight.afdo`、`weights-douyin.json` 与 `PROFILE-DIFF.md`，非 AFDO 包包含对应 `.config`。Addon v1.8.1 与采样 profile 为两版通用附件。

## 安装

- 选择其中一个 AK3 ZIP 安装并重启；两个内核版本不要同时安装。
- 再安装 `Pulse-Kernel-Addon-v1.8.1.zip`，重启后在面板确认控制方式为“内核控制”、`backend=kernel`、`owner=kernel`、`running=1`。
- 回退使用自己备份的完整 boot 分区；只写 `boot_a`，不要动其他分区。

## 验收边界

已通过：Clang 17.0.2、ThinLTO、CFI/SCS、nVHE 隔离、15,610 项导出、厂商模块 CRC、Boot v4、QEMU 启动和 Addon 自动后端。AFDO 版真机刷入后 `boot_a` 回读 SHA-256 与发布 boot 一致，系统正常启动、root 与模块正常，Addon v1.8.1 控制面为 `backend=kernel / owner=kernel / running=1`。没有做真机同负载性能 A/B，不能据此声称流畅度、耗电或回收延迟收益。
