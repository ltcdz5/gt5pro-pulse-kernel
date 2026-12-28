# Pulse EEVDF · Alioth #59 实验预发布（Clang 17）

适用于真我 GT5 Pro（RMX3888 / SM8650 / ColorOS 17 `RMX3888_17.0.0.120(CN01)`）。

这是从 [Alioth W2 #49](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse-eevdf-alioth-w2) 开始累计的实验版，供愿意尝鲜、能自行备份和回退的用户验证。日常使用仍推荐 [Pulse Stable 1215](https://github.com/ltcdz5/gt5pro-pulse-kernel/releases/tag/pulse-stable-1215)。**本次公开重编的 boot 尚未在真机刷测。**

特别感谢 **[shore0227/Alioth_Kernel](https://github.com/shore0227/Alioth_Kernel)** 开放源码。继 W2 的 EEVDF 之后，本版继续引入该项目的 sched_ext、BPF 与 game_opt 实现。能直接沿用的部分保留原实现，其余按 Pulse 6.1.157 和 SM8650 接口适配。69 个对照文件中有 56 个与参考快照逐字节一致，包含 game_opt 全部 22 个对照文件。

## 来源与改动

### EEVDF 与厂商调度

- W2 唤醒补偿仍默认开启，收窄到 SCHED_NORMAL 的普通唤醒，排除初始入队和迁移。换组清理旧执行时间，复用平均虚拟时间快照，处理长睡眠溢出，保留厂商放置判断与组补偿过滤。上限按系统基础时间片和 2 ms 的较小值再折算权重。
- 修正改权重时的虚拟截止时间与运行保护，区分显式自定义时间片和默认值。基础时间片限制在 100 µs 至 100 ms，同步归一化值。恢复普通 tick、HRTICK 和唤醒抢占的延迟重调度，补齐清除路径。
- 恢复 Deadline 双锁后的候选复检、schedutil 限频状态读写与内存屏障。补齐 newidle_balance 失败退避和成本上限、EAS 慢路径组过载判断，以及 SchedTune 分配失败回滚。
- 恢复调度延迟、mmap 锁、CPU cgroup 的厂商钩子及生命周期调用。工具链由 Clang 20 改为 Android Clang 17.0.2（r487747c），单一 ThinLTO 构建，无 AutoFDO。

### sched_ext 与 game_opt

- 开启 SCHED_CLASS_EXT 和组调度支持。移植 struct_ops、BTF、BPF 校验器、内存分配、容器及 cgroup 存储等依赖，适配 ARM64 JIT、fork、任务退出、初始化失败回滚和厂商回调。
- 补齐原厂 game_opt、sched_ext 模块依赖的接口。保留 vendor_dlkm 中的原厂模块。此前同路线真机已观察到两者加载，日常非游戏状态 SCX 可显示 disabled。只有进入游戏且未禁用厂商用户态控制，才具备激活条件。模块加载不代表游戏已被接管。

### Memcomp 与内存管理

- 完善批量压缩的预算和完成结算、缺页读回、零页、folio 生命周期、swap 写回与 shmem 失败清理。保留同步逐页和 8 页批量两种模式，继续使用 Zstd。
- 修正主动回收控制权切换、停止及重新选取的竞态。内核自动模式使用 16% / 20% 水位，中间区间结合近期压力判断。避让忙碌、前台和受保护组，分段复核在线状态、优先级及 memory.min、low、high。忽略已离线 PID 子组遗留的 high 限制。
- 每次预留 8 MiB，按 1 MiB 分段。每 60 秒最多 8 次、64 MiB 请求，实际回收量可能超出请求。增加冷却、快速读回保护及拒绝原因统计。修正可用页估算为零时跳过自动入口的问题，内核自动候选匿名页门槛由 32 降至 16 MiB。
- zsmalloc 增加无 swap 场景的分段整理。持续碎片先复核，池至少 256 MiB 且利用率不高于 50% 时缩短到 10 秒二次确认。整理有额外开销，分段时间为软预算。大量退出应用后物理池可能暂时偏大。

### Pulse Kernel Addon 1.9.4 → 1.9.9

- 增加控制器身份、启动握手、独占锁、残留 owner 恢复与可中断退出。切换后端时回读状态并在失败时回滚，停用回收也保留压缩方式。卸载先核验控制权。auto 按接口可用性选择，申请失败可能直接报错。daemon 的匿名页默认门槛仍为 32 MiB。
- WebUI 分开展示载荷压缩比、物理池效率与利用率，增加后台整理、候选拒绝、等待原因及四份配置比对。已有设置优先。
- 匹配的 **16 GB / .120** 设备上，AppMng 的 12 处内存分级表由 2000-2300-19 调为 2000-2200-19。普通切换和回桌面各移除 L2–3 的 smart-force、L4–5 的 force-speed，QB 两场景各移除 L2–5 的 force-speed。另移除 MemoryDecision 场景 1002 的 5 条 force-speed。共涉及 **4 条 4010 和 17 条 4012**。
- 新增两份覆盖按机型、固件指纹、内存、服务和文件哈希校验，在本机生成。AppMng 不匹配时跳过两份，第二份单独失败时保留合格的第一份。原 OSense、Nirvana 仍按原逻辑处理。保留 L1 cached、over-speed、其他场景、手动清理、一键清理和系统兜底。

### 显示

保留目标面板非零同亮度去重，增加 pulse_bl_dedup_enable、pulse_bl_dedup_ms 运行参数，窗口 0–150 ms，默认 150 ms。零值、失败、设备切换和重叠传输保守放行，不拦截背光突降，不定时补发。

## 验证结果

### 公开版 #59

- Image 为 38,627,840 字节，两次独立构建的 SHA-256 一致。内嵌配置与附件一致，完整 boot 为 201,326,592 字节。偏移 4096 起的载荷与 Image 一致，内核区其余 126,976 字节清零，头尾与模板一致。AK3 内嵌完整镜像逐字节相同，离线核对脚本，未操作真机分区。
- W2 的 15,596 个导出及 CRC 全部保留，新增 49 个。7 个存档厂商模块的 1,090 项 CRC 匹配。复核了两组公开证书和 task_struct、rq、sched_ext_entity 关键偏移。符号核验不能覆盖全部运行时兼容性。
- QEMU TCG 八次 SCX 启动通过。覆盖正常接管、退出、fork、三种初始化回滚，以及观察模块的 9 项回调和卸载。观察模块仅用于虚拟机。
- 另五次 QEMU 内存验证通过。小候选回收 2,048 页，在线 memory.high 保护和离线后兄弟组回收符合预期，四组数据读回一致。kswapd 下 page 与 batch 双向切换，pending、owner 归零，借还配平。RAM swap 打包写回后读取 75,077 次，错误为零，完整性检查通过。
- Addon 在相同工具链两次打包一致，ARM64 控制器与真机验证版逐字节一致。覆盖 21 个配置与异常场景、停止和卸载、锁恢复、六组回放、WebUI 诊断与窄屏显示。

### 真机与专项测试范围

- 同源码 #59 的先行构建已在 RMX3888 .120 启动，核验了 root、1.9.9、batch、内核主动回收开关及四份覆盖文件可见性，未做刷后整槽回读。公开版改用通用构建标识和相对公证书路径，模块整理了说明、注释和许可，两个安装包均未重新真机刷测。
- 先行构建的 2 GiB 合成样本三轮读回一致，压入和读回加权速度分别为 720.7 和 1315.8 MiB/s。一轮因后台批次干扰排除倍率，另两轮载荷比均为 3.912，物理比分别为 3.750 和 3.754。结果受样本、背景负载和池利用率影响，不能推算应用存活率。
- 独立测试配置的 Memcomp KUnit 主套件通过 466 项，失败 0 项，跳过 17 项。量产配置未开启该套件。真实应用长时间切换及保活仍待同负载对照。

## 已知限制

- W2 会改变周期睡眠任务的 CPU 份额，公平性与尾延迟存在取舍。没有 Addon 运行时开关。游戏接管、多级 cgroup 并发迁移、功耗、温控、帧时间和长期稳定性仍需真机验证。
- 文件比对一致只能确认挂载可见。云控、其他服务、缓存进程限制和应用自身退出仍会影响后台。没有全局关闭 4010、4012，也不保证固定保活数或压缩比。减少提前清理可能增加极端压力下的卡顿和集中清理。
- 模块目录只读或删除失败可能留下旧覆盖，传统覆盖的 SELinux 上下文复制失败可能影响服务读取。请查 WebUI、模块日志与实际挂载。若出现异常，先停用模块并重启。
- 历史真机曾出现厂商 proc/sysfs 重复注册警告和 init 异常记录。构建有 BTF 重名警告，已核关键布局。QEMU 无法验证原厂模块全部行为。
- boot 沿用模板头与 AVB 元数据，只替换内核区。旧描述符不证明新载荷通过原厂签名验证。仅限已解锁设备，不要带修改镜像回锁。

## 文件说明

| 文件 | 用途 |
|---|---|
| Pulse2-AK3-RMX3888-17.0.0.120-pulse-eevdf-alioth-59.zip | 内含完整 boot 的 AnyKernel3 安装包 |
| boot-pulse-eevdf-alioth-59-full.img | 完整 boot，供手动安装和核对 |
| Image-pulse-eevdf-alioth-59 | 裸内核，勿直接刷分区 |
| Pulse-Kernel-Addon-v1.9.9.zip | 可选控制模块 |
| source-pulse-eevdf-alioth-59.tar.gz | 完整对应内核、厂商源码、模块源码和构建脚本 |
| W2-to-59.patch | 相对 W2 公开源码的代码增量，证书与配置见 SOURCE |
| config.pulse-eevdf-alioth-59、vmlinux.symvers-pulse-eevdf-alioth-59 | 最终配置、导出及 CRC |
| QEMU-pulse-eevdf-alioth-59.zip | 虚拟机测试摘要和校验结果 |
| RELEASE、SOURCE、VERIFY 文档及 SHA256SUMS | 说明、来源、验证与附件校验 |

## 安装

1. 核对机型、固件与 SHA256SUMS，备份将要写入槽位的完整 boot，确认能自行恢复。安装器不自动备份。
2. 用兼容的刷写工具安装 AK3。沿用 W2 准刷条件，要求 root、Android 17、Oplus 平台、RMX3888、可识别槽位及目标内核至少 Linux 6.1.157。正常写当前槽，识别到已完成待重启的 OTA 时可能写下一槽，Boot HAL 不可用时沿用当前槽。未知 boot 摘要仅提示，不阻止写入。未确认解锁仅警告。条件通过不保证固件匹配，OTA 状态不清楚时请暂缓。写入后校验整槽哈希。
3. 手动安装请只将完整镜像写入已确认的目标 boot_a 或 boot_b。两种方式任选其一。不要写 init_boot、vendor_boot、vbmeta 或 super。
4. 需要控制压缩和主动回收时另装 Addon 1.9.9 并重启。厂商覆盖需要支持 my_stock 的元模块。

## 刷入后确认

~~~sh
adb shell getprop sys.boot_completed
adb shell getprop ro.boot.slot_suffix
adb shell uname -v
adb shell uname -r
adb shell su -c 'cat /sys/kernel/mm/memcomp/exec_mode'
~~~

确认开机完成、槽位符合预期、版本包含 #59 SMP PREEMPT，内核版本为 6.1.157-android14-11-o-gdb34703cc893-gf2a142d8d978-dirty。按实际配置核对 page 或 batch。

## 回退

停用或卸载新增模块，恢复该槽刷前备份的完整 boot。确认槽位和固件匹配后再重启。回退内核不会自动撤销模块配置。

## 来源与许可

感谢 Alioth_Kernel、OnePlusOSS、Linux 与 sched_ext 作者、nakixii/memcomp 和 osm0sis/AnyKernel3。Pulse 原创部分 GPL-2.0-only，内核及厂商文件遵循各自许可，字体 SIL OFL 1.1。详细版本、第三方许可与构建步骤见 [SOURCE](https://github.com/ltcdz5/gt5pro-pulse-kernel/blob/pulse-eevdf-alioth-59/SOURCE-pulse-eevdf-alioth-59.md)。

## 校验值

完整附件见 SHA256SUMS。关键 SHA-256 如下。

- Image `f53e3b32a4274b6643514f66251f3625260fd6f9938cfaa13493f6e9d1aae54e`
- boot `00c5fb0116692022438367a9500b3bf6b6c8482ed2728f6fa0d66a64916fc898`
- AK3 `de3a8567f550ac42dd059db6cc352ab83cd9f744f293ffeab2779b17673b3f27`
- Addon `d9ece4c6eb9bba8e3688f68bc1997fb68ed52c976c41bbff91d325e590f1244f`
