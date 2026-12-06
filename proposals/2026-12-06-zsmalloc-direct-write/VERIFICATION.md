# 验证记录

以下命令在 WSL Ubuntu-24.04 中执行。源码树为 Pulse2 r93 native
(`/home/builder/kwork/r70-arch-research/pulse2-r93-native/kernel/common`)，
输出目录为 `/home/builder/kwork/r70-arch-research/out-r93-prod`。

## 1. 源码基线

| 文件 | 基线 SHA-256 | 打补丁后 SHA-256 |
|---|---|---|
| `mm/zsmalloc.c` | `4486e81c20a9cfa894000db1c19c894939d33d7e4983392e63f58d37ceea799f` | `75c2cc24ad2f90e8db5162a24d22b62566f12aef4591cd62a810e502bea5c762` |
| `mm/memcomp.c` | `59c9d7b90ab557fd1f1720d6f9264589a6912a9de5c2691a5ff8870b08279ebd` | `efc84ba0dfe81cb0891a54a0d22beb060a66bdaaf2c714c629e919f147c7bf80` |
| `include/linux/zsmalloc.h` | `da545a7d7898c404afb5fe8a578fa9e7a0737a05c92824afeb498b6b5b4f4d05` | `aee2a6006352e651c1fde6af8343c55452878b2356b44af1eeda9337fd4054d4` |

补丁应用与 `--dry-run` 均通过。验证完成后已用基线备份恢复三个文件，恢复后
SHA-256 与上表基线一致。

## 2. 编译

环境：

```text
ARCH=arm64 LLVM=1
CC=ccache <toolchain>/clang
LD=<toolchain>/ld.lld
<toolchain>=/home/builder/kwork/kernel_manifest/workspace/toolchains/clang/bin
KBUILD_BUILD_USER=pulse KBUILD_BUILD_HOST=release KBUILD_BUILD_VERSION=93
```

命令：

```sh
make -C /home/builder/kwork/r70-arch-research/pulse2-r93-native/kernel/common \
  O=/home/builder/kwork/r70-arch-research/out-r93-prod -j12 Image
```

结果：

```text
BUILD_OK seconds=25
...
  OBJCOPY arch/arm64/boot/Image
```

改动文件的编译输出中没有 `warning:` 或 `error:`。构建日志中只有既有的
BTF “multiple IDs found” 提示。

## 3. 导出符号

`vmlinux.symvers` 基线 15610 行，候选 15610 行。排序后逐行比较为空：

```sh
comm -3 <(sort baseline/vmlinux.symvers.r93-prod) <(sort out-r93-prod/vmlinux.symvers)
# 无输出
```

新函数检查：

```text
vmlinux.symvers 中 zs_obj_write 行数        : 0
System.map 中 __ksymtab_zs_obj_write 行数   : 0
System.map 本地符号                          : 14491:ffffffc0083ae220 T zs_obj_write
```

## 4. 厂商模块 CRC 闸门

使用基线 `vmlinux.symvers` 和候选 `vmlinux.symvers` 分别跑同一套
`tools/crc_gate3.py`，三组输出文件的 SHA-256 完全相同。

| 模块集 | 扫描模块 | CRC 不符 | TRUE missing | unknown |
|---|---:|---:|---:|---:|
| vendor_boot | 490 | 0 | 28 | 9 |
| vendor_dlkm | 439 | 0 | 28 | 324 |
| system_dlkm | 60 | 0 | 0 | 0 |

基线输出与候选输出的哈希：

| 模块集 | 基线输出 SHA-256 | 候选输出 SHA-256 |
|---|---|---|
| vendor_boot | `AEE54D83...851CF5E4` | `AEE54D83...851CF5E4` |
| vendor_dlkm | `E71C3361...D7DE25848` | `E71C3361...D7DE25848` |
| system_dlkm | `76D5DCAA...747A48F5` | `76D5DCAA...747A48F5` |

28 个 `TRUE missing` 属于既有的 hmbird/SCX 模块族；`unknown` 是模块之间
的互相引用。两组输出完全一致，说明本补丁没有改变闸门结果。

## 5. checkpatch

```sh
perl scripts/checkpatch.pl --no-tree --strict < 0001-mm-zsmalloc-add-zs_obj_write.patch
```

结果：

```text
total: 1 errors, 2 warnings, 0 checks, 128 lines checked
```

- `BUG_ON(!page)` 警告：与同文件 `zs_map_object()` / `zs_unmap_object()`
  的既有写法一致，用于不可恢复的 zspage 损坏。
- 缺少 commit description / Signed-off-by：裸 diff 没有提交头，由 PR
  提交信息补充。

`kmap_atomic` 的弃用警告已通过改用 `kmap_local_page()` 消除。

## 6. 产物

| 项目 | 值 |
|---|---|
| Image 大小 | 37,440,000 字节 |
| Image SHA-256 | `8b634eec9c5bf4d4ce41323a58f6d3fa6b21f7e72114242ed97a0c7c6e9fa0bf` |
| `vmlinux.symvers` SHA-256 | `d5d991e9922270dc398f0f1486afae5336c553ccda802d7a734689cc52b8f0a6` |
| 基线 Image SHA-256 | `1457a9af974e7241dacf6a957a2ce77f9b277f009d954782689a70467339e336` |

## 7. 未执行

- 真机 `fastboot boot` / `dd` 刷写和启动验收。
- KUnit：现有 QEMU/KUnit 运行路径依赖 macOS VZ；WSL 侧没有可直接复用的
  zsmalloc KUnit 启动环境。
- 跨页写入比例统计、`timing_zs_ns` A/B、帧时间和功耗测试。
- `cert_gate.sh`：脚本要求的历史旧钥备份
  `/home/builder/kwork/mc/common/certs/oem_build_time_key.pem.bak-1key-20261125`
  不存在。本次没有修改证书或 `CONFIG_SYSTEM_TRUSTED_KEYS`。

因此本记录只能证明编译、导出符号和厂商模块 CRC 没有回归，不能证明真机
启动或性能收益。
