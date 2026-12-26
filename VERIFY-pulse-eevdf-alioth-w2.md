# Pulse EEVDF · Alioth W2 验证记录

日期：2026-12-26

## 构建身份

| 项目 | 值 |
|---|---|
| 版本串 | `#49 SMP PREEMPT Sat Dec 26 20:06:37 CST 2026` |
| kernel release | `6.1.157-android14-11-o-gdb34703cc893-gf2a142d8d978-dirty` |
| 工具链 | Android Clang 20.0.0（r547379），LLD 20.0.0 |
| Image | 38,418,944 字节，SHA-256 `469dc70f8fe399c80c4bffaaf8548362f217e1f8280eeafa4f7c728499a6e724` |
| 完整 boot | 201,326,592 字节，SHA-256 `e5a60b7bf6fc2d14d9fbd16d89508661ba67096d63e617d4ea106e6adee60510` |
| 配置 | 208,111 字节，SHA-256 `8620a86be7444cf1a27a2eb5df988b21188f86da9e729b2ab9d13be415faa5f5` |
| `vmlinux.symvers` | 936,977 字节，15,596 项，SHA-256 `6fd3a0d2b46b7b636539168eaa8766dde95a7dea71a019fe00654744edfd5444` |
| W2 补丁 | 1,406 字节，SHA-256 `4bc1fe686345cc137aeaefeb1762a1f88f9336521bd6bab487bbe1856e594197` |

`uname -r` 的 `-dirty` 后缀来自 `.scmversion`，对应实际构建状态；未在发布流程中改动内核版本字符串。

## 源码来源与改动

- EEVDF 调度核心来自 [shore0227/Alioth_Kernel](https://github.com/shore0227/Alioth_Kernel) 的 `android14-6.1.141-oki` 开源内核，在 Pulse Linux 6.1.157 / SM8650 基线上完成接口、KABI、rbtree augmented 接口与配置适配。
- 本项目的 W2 修改只作用于 `kernel/common/kernel/sched/fair.c` 的唤醒入队路径。`w2_wakeup_lag` 默认值为 1，范围为 `max(2 * slice, TICK_NSEC)`。
- W2 仅在 `ENQUEUE_WAKEUP`、非 `ENQUEUE_INITIAL`、任务级实体且 CFS 队列非空时重算有界 `vlag`；不改变 slice 长度或权重。
- #49 保留了内核层自动亮度过滤，`kernel/common/drivers/gpu/drm/drm_mipi_dsi.c` 与 D04 修复文件 SHA-256 `1bbadd2f231a1c275aee29675e7503de47cb5ffdf47e20e2c8c835f0355b83d5` 一致。过滤只对目标面板的非零有效同亮度请求，在上次成功后 150 ms 内去重；取消突降拦截，不新增定时补发，仅比较同值而不解释字节序，失效、失败、设备切换或重叠传输时保守放行。
- 公开对应源码位于 `source-pulse-eevdf-alioth-w2.tar.gz`；增量差异见 `W2-bounded-wakeup-lag.patch`。

## 关键配置

- `CONFIG_LOCALVERSION="-android14-11-o-gdb34703cc893"`
- `CONFIG_LTO_CLANG_THIN=y`，`CONFIG_AUTOFDO_CLANG` 未设置
- `CONFIG_ANDROID_VENDOR_HOOKS=y`
- `CONFIG_SCHED_CLASS_EXT` 未设置
- `CONFIG_FAIR_GROUP_SCHED=y`、`CONFIG_GROUP_SCHED_WEIGHT=y`、`CONFIG_CFS_BANDWIDTH` 未设置
- `CONFIG_HZ=250`、`CONFIG_KASAN=y`、`CONFIG_KFENCE=y`、`CONFIG_SCHED_DEBUG=y`
- `CONFIG_MEMCOMP=y`、`CONFIG_MEMCOMP_PROACTIVE_CONTROLLER=y`

## boot 与 AK3 校验

- 完整 boot magic 为 `ANDROID!`；偏移 4096 起、长度等于 `Image.pulse-eevdf-alioth-w2` 的 payload 与之逐字节一致。
- boot header 与 AVB 元数据继承自已验证镜像，未生成新 AVB 或模块签名密钥。header 保留模板的 `kernel_size` 字段（38,754,816），大于本版 Image 的 38,418,944 字节；该完整 boot 已通过目标机启动验证。继承元数据不代表原厂签名认证。
- AK3 由 Stable 1215 AK3 模板生成，替换内嵌 boot、版本文案、SHA-256 与 RMX3888 型号检查；其余 `update-binary`、`updater-script`、`ak3-core.sh`、`busybox` 和 `LICENSE` 与模板一致。
- AK3 内嵌 `pulse2-boot.img` 与完整 boot 逐字节一致，zip 完整性与 `sh -n anykernel.sh` 校验通过。
- AK3：`Pulse2-AK3-RMX3888-17.0.0.120-pulse-eevdf-alioth-w2.zip`，16,076,337 字节，SHA-256 `d34b1301c292c7337198b267e5a04821b875973d81a1fa8f46b0ccfd6f004dd8`。

## QEMU 对照（TCG，非真机）

环境为 QEMU TCG AArch64、cortex-a710、1024 MB，六种拉丁方顺序，每配置六轮。

| vCPU | 指标 | Alioth 原始 EEVDF | W2 |
|---:|---|---:|---:|
| 2 | `tput_stat` 迭代中位 | 14,630 | 14,552 |
| 2 | 上下文切换中位 | 2,594 | 2,589.5 |
| 2 | `schedcheck` P50 / P95 / P99（µs） | 317.5 / 2,886.5 / 4,429.5 | 263 / 396.5 / 501.5 |
| 8 | `tput_stat` 迭代中位 | 43,270 | 43,945 |
| 8 | 上下文切换中位 | 3,947.5 | 4,037.5 |
| 8 | `schedcheck` P50 / P95 / P99（µs） | 313.5 / 3,869 / 4,614 | 290 / 446.5 / 531 |

周期任务份额对照采用 nice=0、1 ms CPU / 1 ms 睡眠周期任务与常驻自旋任务并行运行 6 秒：

- Alioth 原始 EEVDF：周期任务 1.869 s，常驻任务 3.863 s。
- W2：周期任务 2.718 s，常驻任务 2.939 s。

该结果说明 W2 给予周期睡眠者额外虚拟运行时间 credit，是一项明确的公平性与唤醒延迟取舍。

最终 #49 镜像的独立 QEMU 结果：

- 2 vCPU：`schedcheck` P95 590 µs，`tput_stat` 16,846，`reclaim` PASS。
- 8 vCPU：`schedcheck` P95 276 µs，`tput_stat` 46,499，`reclaim` PASS。
- 日志未见 panic、Oops 或 BUG。

## 真机结果

- 设备：RMX3888 / SM8650 / ColorOS 17 `.120`，活动槽 `_a`。
- #49 完整 boot 已写入 `boot_a` 并成功启动；`sys.boot_completed=1`。
- root、Wi-Fi、蓝牙和屏幕 Awake 状态正常。
- 真机验证仅覆盖启动与基础连接；没有把 QEMU 结果当作真机功耗、CPU PSI、Binder 延迟或帧截止数据。

## 未验证项与已知问题

- 未完成真机帧时间、游戏、功耗、温升、CPU PSI 与长期稳定性 A/B。
- `CONFIG_SCHED_CLASS_EXT=n` 下 4 个 SCX tracepoint 未定义，`oplus_bsp_game_opt` 未加载；其余主要 OPlus 调度模块已加载。
- 启动日志仍保留厂商 proc/sysfs 重复注册 WARNING，以及 crash 缓冲中的既有 init SIGABRT 类记录；本轮未见新的 panic、Oops 或 BUG。
- boot 容器沿用模板 header 与 AVB 元数据并只替换 payload 前缀；未另行宣称原厂 AVB 签名认证。
- 未重新执行完整 Memcomp KUnit、长时间压力或全模块样本回归。
