# Pulse2 #70b · codec 持久化维护版

#70b 是 #70 的 boot 打包维护修复，**内核载荷仍是 #70**，`Image.r70` 的 SHA-256 不变。本次只改 boot header 的 cmdline，补上 `memcomp.codec_wait=1`，让 MemGuard 保存的压缩算法在重启后真正生效。

## 根因与修复

#70 的 boot header cmdline 为空。MemGuard 在 `post-fs-data.sh` 启动 30 秒窗口内写 `compressor`，但内核因为缺少 `memcomp.codec_wait=1` 没有等待，直接使用默认 Zstd，导致 WebUI 显示的设置与实际运行不一致。用户把算法切到 LZ4 后重启仍然回到 Zstd，就是这个原因。

#70b 只把 boot header cmdline 改为：

```text
memcomp.compressor=lz4 memcomp.codec_wait=1
```

效果：

- MemGuard 可以在开机窗口内写入保存的 LZ4 或 Zstd，重启后保持。
- 模块没有写入时，默认使用 LZ4。
- 其他配置、内核代码、`Image.r70`、kABI、模块 CRC 与 #70 相同。

## 真机验收

- `boot_compressor=locked`，`compressor=lz4`，`async_enabled=unavailable`（LZ4 同步，符合预期）。
- 128 MiB 匿名映射压出后 RSS 由 130,952 KiB 降至 12 KiB，顺序与稀疏回读数据校验通过。
- Wi‑Fi 联网验证通过，`rmnet_data0` 建链，蓝牙驱动加载。
- 分区写入 `boot_a` 后完整 boot 回读 SHA-256 为 `556861c8ac3d4c8d01813d8787277a0e04ca3b16e810d02c5e6e1771c3847101`。

## 下载

| 文件 | 说明 |
| --- | --- |
| `Pulse2-AK3-RMX3888-17.0.0.120-70b.zip` | AK3 安装包，支持从白名单内 #70、#69 等版本升级；重复安装 #70b 直接退出。安装器离线验证；本次真机写入采用 `dd`，不自动备份 |
| `boot-pulse2-r70b-codec-full.img` | 完整 boot，SHA-256 `556861c8ac3d4c8d01813d8787277a0e04ca3b16e810d02c5e6e1771c3847101` |
| `boot-pulse2-r70b-codec-small.img` | 仅用于 `fastboot boot` 临时引导，SHA-256 `8c9409787afc18c443861dee42a1f630dac461cee72f1033dac5d14d7d138f22` |
| `Image.r70` | #70b 实际内核载荷，SHA-256 `03c44cecbb58654191d475b7881690f40efaa941c8608143bce0d1f62c582681` |
| `config.pulse2-r70` / `vmlinux.symvers-r70` | 与 #70 相同的发布配置和符号表 |
| `pulse2-r70-source.tar.gz` | #70 对应完整源码，构建说明见 `source-r70b/README.md` |
| `Pulse2-R70b-Cmdline-Fix.zip` | boot cmdline 修补脚本、复现说明和校验值 |
| `Pulse-MemGuard-v1.5.0.zip` | 配套厂商内存管理干扰屏蔽模块，支持 codec 持久化 |
| `Pulse2-R70b-Verification-Report.md` | 本轮验证记录 |
| `sha256sums-r70b.txt` | 全部附件校验清单 |

完整 boot 沿用原厂 AVB 元数据，不代表通过原厂签名验证。刷前请备份目标槽原 boot；回退时将备份写回同一 boot 分区。#70 完整 boot SHA-256 为 `5e7fd04b48b7ca74aeca05dc4cd7fa4907aed2ae39b39218c1aa78d8bc83a4fe`，#69 为 `2df5d10b9a97fc948b8c8178f429ebc726663382eb09e8a33836a3b1a9de5fdd`。

仅供学习交流与个人测试开发。真机刷写验证仅覆盖真我 GT5 Pro（RMX3888）ColorOS `17.0.0.120(CN01)`，不是稳定版；刷写风险自行承担。
