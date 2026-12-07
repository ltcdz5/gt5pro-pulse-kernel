# Pulse2 #95 验收记录

日期：2026-12-07。状态：发布版（GitHub Pre-release，tag `pulse2-r95`）。

## 版本与产物

| 项目 | AutoFDO | ThinLTO |
|---|---|---|
| 构建标识 | `#95 SMP PREEMPT Mon Dec 7 12:35:00 CST 2026` | 同左 |
| Image | `Image.r95-afdo` 38,881,792 B | `Image.r95-thinlto` 38,554,112 B |
| Image SHA-256 | `092fc761d41f9f7ad249151b39caa8596dbafdf0ff25e1ddbf667ccdbc7c0ec5` | `42bfa10a2b688f52bf3b454689bfbf7ebe05fe1c967d181b270495b00196b855` |
| 完整 boot | `boot-pulse2-r95-afdo-full.img` | `boot-pulse2-r95-thinlto-full.img` |
| 完整 boot SHA-256 | `ef6b237ce84e7c106368a4cbdf64879d295fb01a278d8501640c0397691c9ab0` | `f948271b5eff4447db517524af1877078fc090dd56853180ec26db01abc3f955` |
| 小 boot SHA-256 | `01c85de26c7e1bbb3e4fd6eebaea0f3eb2af829aef82e9ad0a0eeb5e0ced5260` | `cf31635c2b773116452c2776ecbe0aa127f27cbee42faff717e1eade37115139` |
| AK3 | `Pulse2-AK3-RMX3888-17.0.0.120-95-afdo.zip` | `Pulse2-AK3-RMX3888-17.0.0.120-95-thinlto.zip` |
| AK3 SHA-256 | `4ac4207a5a7689bfaadea1c9d7da4790550d4fcf37433acd677441b99863c944` | `676da33ffab61980f9a83f3509468761445dbbf7ec14bd2e630aee0f42b293a1` |
| 配置 SHA-256 | `9db4568f506cf0dd4347587dc1687789c6bff9fa0b5a542ede4148dc60a3bd74` | `b494ea51b4af247c4137fafd15ff42643bbf4fbe4bbccf1ef6bfe8a75b78db43` |
| symvers SHA-256 | `c103c470fb6232a37e3413085c8e8e74d738cb77259dd2f27a1beed8c7a0f6c0` | 同左 |

源码归档：`pulse2-r95-source.tar.gz`，293,540,849 B，SHA-256 `5e080361e661b695271e4e72f22044524bee77a2a6ec5b251c342a17a2202999`。归档包含 `configs/`、`symbols/`、profile 和构建说明。

## 构建配置

- 两版均为 `CONFIG_LTO_CLANG_THIN=y`；AutoFDO 版 `CONFIG_AUTOFDO_CLANG=y`，ThinLTO 版 `# CONFIG_AUTOFDO_CLANG is not set`。
- 与 #91 生产配置相比，两版仅增加 LTO/AutoFDO 所需选项；AutoFDO 与 ThinLTO 配置文件之间只有 `AUTOFDO_CLANG` 一项差异。
- AutoFDO 的 `mm/.memcomp.o.cmd`、`mm/.zsmalloc.o.cmd`、`mm/.vmscan.o.cmd` 均含 `-fprofile-sample-use=<profile>`；链接命令含 `--lto-sample-profile=<profile>`。ThinLTO 版不含抽样参数。

## Profile 匹配

- profile：`kernel-93-final.afdo`，SHA-256 `c87462e1e288434996ae31db84f4eabaa36ea561cfecc0be085e11db9759ea31`。
- 6,317 个顶层函数；与 #95 AutoFDO 的 `System.map` 按精确名称匹配 5,982 个，覆盖 95.82% 计数权重；ThinLTO 版匹配 6,074 个，覆盖 97.28%。这是名称覆盖率，不是编译器实际应用率。
- 采样源为 #93 ThinLTO 真机数据，含已移除的 #93 kmap。本版只保留 #92 直写，因此属于“同代功能树的近似 profile”，不是严格同源码 profile；未做新采样。

## 符号、厂商模块与证书

- 两版 `vmlinux.symvers` 排序后与 #91 逐行一致，均 15,610 行；文件哈希不同仅因 LTO 输出行序。排序内容摘要均为 `68eff2073a9e5a7ca4477451f98302ba9e8392c5c3ef29de2bb763fc61c0dc05`。
- `crc_gate3.py`：vbm 490 个模块、vendor_dlkm 439、system_dlkm 60；CRC mismatch 0；既有缺失分别为 28/28/0。
- `CERT_GATE PASS`：证书列表与 Image 均包含两张 1357 字节 OEM 公钥。
- boot v4 头、原 cmdline 和内核载荷逐字节一致；AVB 元数据继承自底包，不代表原厂签名验证通过。
- AK3：沿用已验证的 relaxed 模板；两个包的 `expected` 分别指向对应完整 boot 的 SHA-256，payload 回读一致，`sh -n` 通过。模板只做版本字串替换，未改变分区选择、机型/Android/内核版本检查或回读逻辑。

## 离线启动与数据

ARM64 QEMU TCG，4 vCPU、896 MiB，zstd 混合异步同负载：

| 构建 | 目标校验 | 压力校验 | 异步批次 | 结果 |
|---|---:|---:|---:|---|
| AutoFDO | 28,672 页 | 179,200 页 | 4,380 | `MIX RESULT PASS` |
| ThinLTO | 28,672 页 | 179,200 页 | 4,350 | `MIX RESULT PASS` |

两轮均无数据 mismatch、OOM、panic 或真实 swap。原始日志在 `raw/r95-afdo.log`、`raw/r95-thinlto.log`。

## 真机状态

- 2026-12-07 仅写 `boot_a` 刷入 AutoFDO 完整镜像，回读 SHA-256 `ef6b237ce84e7c106368a4cbdf64879d295fb01a278d8501640c0397691c9ab0`。
- 重启后 `sys.boot_completed=1`、`ro.boot.slot_suffix=_a`、`uname -v=#95 SMP PREEMPT Mon Dec 7 12:35:00 CST 2026`、`uname -r=6.1.157-android14-11-o-gdb34703cc893`。
- Memcomp `compressor=zstd`、`async_enabled=1`、`async_proactive=1`；`lsmod` 628 条；未发现 panic、Oops 或 CFI failure。

## 结论与限制

本候选通过构建、符号、厂商 CRC、双公钥、boot 载荷、离线启动和真机启动验收。**没有新增可归因的性能收益结论**：#92 直写的既有 W1 结果不能直接外推到 #95 的 Android 日用；AutoFDO 的既有 QEMU 对照也未形成稳定收益。真机帧时间、保活、功耗、深睡及长期稳定性未测。
