# Pulse EEVDF · Alioth W2 实验预发布（Clang 20）

适用于真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17 `RMX3888_17.0.0.120(CN01)`）。

这是一个独立的实验性 Pre-release，供愿意尝鲜、能自行备份和回退的用户试用。它不是稳定版，不替代 [Pulse Stable 1215](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse-stable-1215)，README 的推荐基线仍是 Stable 1215。

本版为单一构建：Android Clang 20.0.0（r547379）+ ThinLTO，无 AutoFDO。

## 来源与改动

- **EEVDF 核心来源**：调度核心移植自 [shore0227/Alioth_Kernel](https://github.com/shore0227/Alioth_Kernel) 的 `android14-6.1.141-oki` 开源内核，并针对 Pulse 的 Linux 6.1.157 / SM8650 基线完成了接口、KABI 与配置适配。上游并未为本实验版背书。
- **本地 W2 修改**：在唤醒入队路径，将落后于 `avg_vruntime` 的虚拟时间差转换为有界正 `vlag` credit，上限为 `max(2 * slice, TICK_NSEC)`；不改变 slice 长度和任务权重。本镜像默认全局启用 W2。
- W2 会提高周期睡眠任务所占 CPU 份额，是以公平性语义换取更低唤醒尾延迟的显式取舍，不属于上游 EEVDF 正确性修复。相关 QEMU 观察和尝试见 [Alioth_Kernel issue #1](https://github.com/shore0227/Alioth_Kernel/issues/1)。
- 保留 Pulse 的 Memcomp 精简同步执行与 OPlus 厂商代码兼容。
- **保留内核层自动亮度同值去重**：仅对目标面板的非零有效同亮度请求，在上次成功后 150 ms 内去重；取消会误拦背光突降的逻辑。仅比较同值，不解释亮度字节序；零值、失败、失效、设备切换或重叠传输保守放行，不新增定时补发。
- `CONFIG_SCHED_CLASS_EXT=n`；受此影响，`oplus_bsp_game_opt` 因缺少 4 个 SCX tracepoint 符号不会加载。

## 验证结果

- 版本串：`uname -v` 为 `#49 SMP PREEMPT Sat Dec 26 20:06:37 CST 2026`；`uname -r` 为 `6.1.157-android14-11-o-gdb34703cc893-gf2a142d8d978-dirty`。
- `Image`：38,418,944 字节，SHA-256 `469dc70f8fe399c80c4bffaaf8548362f217e1f8280eeafa4f7c728499a6e724`。
- 完整 boot：201,326,592 字节，SHA-256 `e5a60b7bf6fc2d14d9fbd16d89508661ba67096d63e617d4ea106e6adee60510`。boot 偏移 4096 起的 kernel payload 与 `Image` 逐字节一致。
- QEMU（TCG，非真机）六轮对照：在同一构建上通过 `w2_wakeup_lag=0/1` 对比，相对 Alioth EEVDF 原始行为，W2 将 2/8 vCPU `schedcheck` P95 中位从 2,886.5/3,869 µs 降到 396.5/446.5 µs；吞吐和上下文切换变化较小。
- QEMU 公平性对照：1 ms CPU / 1 ms 睡眠的周期任务与常驻任务并行时，周期任务所得时间由 1.869 s 变为 2.718 s，常驻任务由 3.863 s 变为 2.939 s，量化了 W2 的 sleeper credit 取舍。
- 最终 #49 的 QEMU 回归：2/8 vCPU `schedcheck` P95 为 590/276 µs，`tput_stat` 为 16,846/46,499，2/8 vCPU `reclaim` 均通过，未见 panic、Oops 或 BUG。
- 真机启动验证：同一完整 boot 已写入 RMX3888 活动槽并成功启动，`sys.boot_completed=1`，root、Wi-Fi、蓝牙和屏幕唤醒状态正常。真机验证仅覆盖启动与基础连接，不是性能或功耗 A/B。

## 已知限制

- 本版不是相对 CFS 或原版 EEVDF 的全面性能提升。W2 默认全局开启，未提供 Addon 或 WebUI 运行时开关；改变策略需要重建或修改启动参数。
- QEMU 不能证明真机功耗、CPU PSI、Binder 延迟、帧截止、游戏体验或长期稳定性改善。真机完整电池与稳定性矩阵尚未完成。
- `CONFIG_SCHED_CLASS_EXT=n` 导致 `oplus_bsp_game_opt` 不加载；其余主要 OPlus 调度模块已加载。
- 启动日志仍保留厂商 proc/sysfs 重复注册 WARNING，以及 crash 缓冲中的既有 init SIGABRT 类记录；本次启动未见新的 panic、Oops 或 BUG。
- 仅面向真我 GT5 Pro / RMX3888 / ColorOS 17 `.120`；其他机型或固件不要刷入。
- boot 复用已验证镜像的 header 与 AVB 元数据，仅替换 kernel payload，未生成或更换签名密钥；继承的 AVB 元数据不代表原厂签名认证。
- 刷写前必须备份当前 `boot`，风险自行承担。

## 文件说明

| 文件 | 用途 |
|---|---|
| `Pulse2-AK3-RMX3888-17.0.0.120-pulse-eevdf-alioth-w2.zip` | AK3 刷机包（内嵌完整 boot） |
| `boot-pulse-eevdf-alioth-w2-full.img` | 完整 boot 镜像，手动 `dd` 使用 |
| `Image.pulse-eevdf-alioth-w2` | 内核 `Image` |
| `config.pulse-eevdf-alioth-w2` | 内核配置 |
| `vmlinux.symvers-pulse-eevdf-alioth-w2` | 导出符号/CRC 清单 |
| `W2-bounded-wakeup-lag.patch` | 相对 Alioth EEVDF 移植基线的 W2 增量补丁 |
| `QEMU-pulse-eevdf-alioth-w2.tar.gz` | QEMU 调度对照日志与基准源码 |
| `source-pulse-eevdf-alioth-w2.tar.gz` | 对应源码、配置、补丁、构建说明与校验信息 |
| `Pulse-Kernel-Addon-v1.9.4.zip` | 配套附加模块 |
| `RELEASE-pulse-eevdf-alioth-w2.md` | 本说明 |
| `VERIFY-pulse-eevdf-alioth-w2.md` | 验证记录 |
| `SOURCE-pulse-eevdf-alioth-w2.md` | 源码来源与构建说明 |
| `SHA256SUMS` | 全部附件 SHA-256 |

## 安装

1. 备份当前活动槽 `boot`，确认设备已解锁并具备 KernelSU / APatch root。
2. 用 Kernel Flasher / Recovery 安装 AK3 zip（安装器会校验 RMX3888、Android 17、Oplus 平台、目标内核版本、槽位/OTA 状态与镜像哈希，写入后回读校验）；或手动 `dd` 完整 boot 到当前活动槽 `boot_a` / `boot_b`。
3. 不要刷写 `init_boot`、`vendor_boot`、`super` 或其他分区。
4. 需要管理 Memcomp 模式或主动回收时，安装 `Pulse-Kernel-Addon-v1.9.4.zip`，并确保有支持 `my_stock` 的元模块。

## 刷入后确认

```sh
adb shell getprop sys.boot_completed
adb shell getprop ro.boot.slot_suffix
adb shell uname -v
adb shell uname -r
adb shell su -c 'cat /sys/kernel/mm/memcomp/exec_mode'
```

- `uname -v` 应包含 `#49 SMP PREEMPT Sat Dec 26 20:06:37 CST 2026`。
- `uname -r` 应为 `6.1.157-android14-11-o-gdb34703cc893-gf2a142d8d978-dirty`。
- 默认 `exec_mode=page`，可在 Addon 中切换为 `batch`。

## 回退

把刷前备份的 boot 写回当前活动槽；只操作 `boot_a` / `boot_b`。也可回退到 Pulse Stable 1215 的完整 boot。

## 校验值

见 `SHA256SUMS`。关键值：

- Image：`469dc70f8fe399c80c4bffaaf8548362f217e1f8280eeafa4f7c728499a6e724`
- 完整 boot：`e5a60b7bf6fc2d14d9fbd16d89508661ba67096d63e617d4ea106e6adee60510`
- AK3：`d34b1301c292c7337198b267e5a04821b875973d81a1fa8f46b0ccfd6f004dd8`
- QEMU 证据包：`a96752915da9d8d017307e398425837c76eaefcda59680a66486ec500f84549e`
