# Pulse2 #91 ThinLTO 实验测试版 · 不建议刷入

> **仅作为测试版本，不建议刷入。**
>
> 这是基于 #91 的个人实验构建，不是正式版，也不替代 `pulse2-r91`。没有完成正式三轮性能矩阵、长期稳定性、60 应用保活、深睡、功耗和帧时间验证。除非你明确知道如何备份和回退，并愿意承担实验风险，否则不要刷入。

## 构建定位

- 基线：Pulse2 #91 生产源码与生产配置。
- 唯一配置变化：启用 `CONFIG_LTO_CLANG_THIN`。完整差异见 `config.diff`。
- 构建标识：`#91-thinlto-test`。
- `uname -r` 保持 `6.1.157-android14-11-o-gdb34703cc893`。
- 未修改 Memcomp、MGLRU、Zstd、混合异步、主动回收、CFI/KCFI、模块签名、OEM 公钥或内核版本名称。
- 只提供 AK3 安装包，不提供独立 boot 或 Image。避免把实验构建包装成可直接手工刷写的版本。

## 已验证内容

- ThinLTO 确实生效：配置包含 `CONFIG_LTO=y`、`CONFIG_LTO_CLANG=y`、`CONFIG_LTO_CLANG_THIN=y`，构建命令包含 `-flto=thin`，链接阶段执行 ThinLTO 优化。
- 配置差异只有 LTO 相关项，详见 `config.diff`。
- 导出符号共 15,610 条；排序后与 #91 完全一致，名称和 CRC 没有新增或删除。`vmlinux.symvers` 文件 SHA 不同仅因行序变化。
- 双 OEM 公钥证书闸门通过。
- Image 大小：38,554,112 字节；#91 为 37,440,000 字节，约增加 3.0%。
- AK3 内 `pulse2-boot.img` 的 SHA-256 与 ThinLTO 完整 boot 一致；安装器只写当前槽 `boot`，并在写入后回读校验。
- ARM64 QEMU 冒烟：W1 数据校验、W2 工作集切换、W3 回读校验通过；未发现 panic、OOM 或数据校验失败。
- 个人设备启动冒烟：`#91-thinlto-test` 能启动，628 个厂商模块加载，Wi‑Fi 正常，Memcomp 为 `zstd / async=1 / proactive=1`，128 MiB 压缩回读 `PASS` 和 `SPARSE-PASS`，未发现 panic 或 CFI failure。

## 未完成与风险

- 正式三轮 W1/W2/W3 性能对照没有完成，不能据此宣称 ThinLTO 带来性能收益。
- 没有长期稳定性、功耗、保活、深睡、相机和游戏场景验证。
- ThinLTO 可能影响厂商模块、CFI、内联和边界场景；当前只有冒烟证据。
- AK3 内的 boot 沿用底包 AVB 元数据，不代表通过原厂签名验证。
- 不建议作为日用版本，也不建议没有回退镜像的用户刷入。
- 不提供独立 boot 镜像；如果 AK3 安装失败，必须用你自己的原有 boot 备份回退。

## 附件

- `Pulse2-AK3-RMX3888-17.0.0.120-91-thinlto.zip`（SHA-256 `4e2a267d301be0db2981e91086a379afcd9d9f823e6ba0922b4f9a7bb459a875`）
- `config.pulse2-r91-thinlto`
- `config.diff`
- `vmlinux.symvers-r91-thinlto`
- `build-prod.log`
- `SHA256SUMS-r91-thinlto.txt`
- `VERIFY-pulse2-r91-thinlto.md`

仅供学习交流与个人测试开发。刷写风险自行承担。
