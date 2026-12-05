# Pulse2 #91 · 本地日用测试候选

适用于 Android 17 的 Oplus/OPPO 平台设备。在 Android root 工具或兼容 AnyKernel3 的 Kernel Flasher/Recovery 中安装，按当前槽写入 `boot`。不自动备份。请先准备原有完整 boot。

安装器检查 Oplus 厂商属性、Android 17 和待写入 boot 内核版本不低于 Linux 6.1.157。当前 boot 的 SHA-256 只作为提示，不再限制原厂 boot 或其他历史 boot 变体。分区容量只拒绝小于镜像的情况，容量不同会显示警告。写入后回读校验；失败后不要重启。

内核启动兜底算法为 Zstd；MemGuard 已保存的配置会覆盖它。在 MemGuard 选 Zstd（重启生效）及混合异步（后台 kswapd 异步，直接回收仍同步）。保留 Zstd 全同步开关。LZ4 不提供异步。ZIP 不安装或重置 MemGuard。

#91 新增 Memcomp 主动回收异步执行：cgroup v2 `memory.reclaim` 可以复用现有异步压缩批次，由配套 Pulse Kernel Addon 1.7.0 在主动回收启停时自动开关 `/sys/kernel/mm/memcomp/async_proactive`。写 0 或停用 Addon 主动回收会立即退回同步路径。

本镜像为离线验证候选，安装器已离线核对，尚未宣称通过真机启动或长期稳定性验证。包含从底包继承的 AVB 元数据，不是原厂签名镜像。仅供个人测试。

安装模板：osm0sis/AnyKernel3，提交 `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1`；许可证随包附带。
