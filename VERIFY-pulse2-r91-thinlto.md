# Pulse2 #91 ThinLTO 验证记录

## 结论

该构建通过 ThinLTO 配置生效检查、导出符号一致性检查、双 OEM 公钥闸门、完整 boot 载荷一致性检查、QEMU 冒烟和个人设备启动冒烟。它不是正式性能版本，不能据此得出 ThinLTO 的性能结论。

## 构建信息

| 项目 | 值 |
|---|---|
| 构建标识 | `#91-thinlto-test` |
| 内核版本 | `6.1.157-android14-11-o-gdb34703cc893` |
| 配置 SHA-256 | `7ef193e8af27a17e813be4c427d4d592828f081a30f9ab4a94edc54400eac72b` |
| 符号表 SHA-256 | `c103c470fb6232a37e3413085c8e8e74d738cb77259dd2f27a1beed8c7a0f6c0` |
| Image SHA-256 | `be4fa10132c3d283c28513f1eb88be7bc3e137c237783aa11c483590a49993d8` |
| 完整 boot SHA-256 | `8c236ec440b9fd6ef6860ce0fdf4ad56079d4a142187154802dbad25f74120b2` |
| 临时 boot SHA-256 | `b6742295ecc2a0f916d28638b1b59555304fcb1b59e3aaebd3dbcd0e45b5e7d1` |
| AK3 SHA-256 | `4e2a267d301be0db2981e91086a379afcd9d9f823e6ba0922b4f9a7bb459a875` |

## 配置差异

相对于 #91 生产配置只增加或切换以下 LTO 项：

- `CONFIG_LTO=y`
- `CONFIG_LTO_CLANG=y`
- `CONFIG_LTO_NONE` 关闭
- `CONFIG_LTO_CLANG_THIN=y`

完整差异保存在 `config.diff`。

## 兼容性检查

- 导出符号：15,610 条。
- 排序后符号名称与 CRC：与 #91 完全一致。
- 双 OEM 公钥：证书闸门通过。
- 完整 boot：内核载荷 MD5 与 `Image.r91-thinlto` 一致。
- AK3：`pulse2-boot.img` 的 SHA-256 与 ThinLTO 完整 boot 一致，安装脚本 `sh -n` 通过。

## 运行验证

### QEMU 冒烟

- W1：数据校验通过。
- W2：8 个 worker、32 次工作集切换校验通过。
- W3：131,072 页回读校验通过。
- 未发现 panic、OOM 或数据校验失败。

### 个人设备冒烟

- `uname -v` 包含 `#91-thinlto-test`。
- 厂商模块加载数量：628。
- Wi‑Fi 正常。
- `compressor=zstd`、`async_enabled=1`、`async_proactive=1`。
- 128 MiB 压缩回读：`PASS`。
- 稀疏回读：`SPARSE-PASS`。
- 未发现 panic、Oops 或 CFI failure。

## 未验证

- 正式三轮性能对照。
- 长期稳定性、功耗、保活、深睡、相机和游戏场景。
- AK3 在真机 Kernel Flasher/Recovery 的实刷路径。

**该版本仅作为实验测试版，不建议刷入。**
