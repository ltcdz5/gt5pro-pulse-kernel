# Pulse2 #70b 验证记录

日期：2026-12-01

## 结论

#70b 是 #70 的 boot 打包维护修复。内核载荷、配置、kABI 和 `vmlinux.symvers` 不变，只修改 Android boot header 的 cmdline，补上 `memcomp.codec_wait=1`，使 MemGuard 保存的压缩算法可以在重启后生效。

## 构建与镜像核对

| 项目 | 结果 |
| --- | --- |
| 完整 boot | 201,326,592 字节，SHA-256 `556861c8ac3d4c8d01813d8787277a0e04ca3b16e810d02c5e6e1771c3847101` |
| 小镜像 | 37,707,776 字节，SHA-256 `8c9409787afc18c443861dee42a1f630dac461cee72f1033dac5d14d7d138f22` |
| 内核载荷 | 从完整 boot 偏移 4096 提取 37,440,000 字节，SHA-256 `03c44cecbb58654191d475b7881690f40efaa941c8608143bce0d1f62c582681`，与 `Image.r70` 一致 |
| 与 #70 完整 boot 差异 | 仅 43 个字节，位置 45–87（1-based），全部位于 boot header cmdline 字段（offset `0x2C`，512 字节） |
| cmdline | `memcomp.compressor=lz4 memcomp.codec_wait=1` |

## AK3 核对

| 项目 | 结果 |
| --- | --- |
| 包名 | `Pulse2-AK3-RMX3888-17.0.0.120-70b.zip` |
| SHA-256 | `818f634201576a3e6db51dc6681633c817251b9a25c0a4b4ab52be886746a150` |
| 内置 `pulse2-boot.img` | SHA-256 `556861c8ac3d4c8d01813d8787277a0e04ca3b16e810d02c5e6e1771c3847101` |
| `expected` | 同上 |
| `stock` | `240ffe35e8c2847c0eaf0cc1cb81c665e8a587c140e0db01373fdfde989ef828` |
| 白名单 | 含 #70 `5e7fd04b...`、#69 `2df5d10b...` 及历史版本 |
| 重复安装 | 匹配 #70b 时输出 already installed 并退出 |
| 语法检查 | `bash -n anykernel.sh` 通过 |

本机真机写入采用 `dd`，AK3 仅做离线校验，未在真机执行安装。

## 真机验收

- `boot_compressor=locked`，`compressor=lz4`，`async_enabled=unavailable`（LZ4 同步）。
- 128 MiB 匿名映射压出后 RSS 由 130,952 KiB 降至 12 KiB，顺序与稀疏回读校验通过。
- Wi‑Fi 联网验证通过，`rmnet_data0` 建链，蓝牙驱动加载。
- 写入 `boot_a` 后完整 boot 回读 SHA-256 一致。

## 未覆盖

- 未做长时稳定性、应用保活、前台帧时间和功耗专项对照。
- 未在真机执行 AK3 安装流程。
- 未验证 Zstd 模式下长时间后台异步行为。

## 回退

- #70 完整 boot：`5e7fd04b48b7ca74aeca05dc4cd7fa4907aed2ae39b39218c1aa78d8bc83a4fe`
- #69 完整 boot：`2df5d10b9a97fc948b8c8178f429ebc726663382eb09e8a33836a3b1a9de5fdd`
- 原厂 `boot_b` 备份：`work/backup-20261123/boot_b.img`，MD5 `0f6dc971e2582345bb44b19acff25c66`
