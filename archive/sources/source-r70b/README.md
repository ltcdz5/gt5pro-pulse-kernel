# Pulse2 #70b 源码与复现说明

#70b 是 #70 的 **boot 打包维护修复**，不是新的内核编译。内核源码、配置、
`Image.r70`、`vmlinux.symvers` 和 kABI 都与 #70 完全相同；唯一改动是
Android boot header 的 cmdline 字段：

```text
memcomp.compressor=lz4 memcomp.codec_wait=1
```

## 为什么需要

#70 的 boot header cmdline 为空，没有 `memcomp.codec_wait=1`。内核因此不会
打开 30 秒的算法选择窗口，MemGuard 在 `post-fs-data.sh` 写入的已保存 codec
会被忽略，系统回退到 `CONFIG_MEMCOMP_DEFAULT_COMPRESSOR="zstd"`。#70b 补上
该参数后，MemGuard 保存的 LZ4/Zstd 会在开机窗口内生效；如果模块没有写入，
默认使用 LZ4。

## 复现

从 #70 的完整和小镜像生成 #70b：

```sh
python3 patch_boot_cmdline.py \
  --full-in boot-pulse2-r70-full.img \
  --full-out boot-pulse2-r70b-codec-full.img \
  --small-in boot-pulse2-r70-small.img \
  --small-out boot-pulse2-r70b-codec-small.img \
  --image Image.r70
```

脚本会校验输入/输出 SHA-256，并拒绝覆盖已有输出（需要时加 `--force`）。
它只改 boot header 的 cmdline 字段；内核载荷、ramdisk、AVB footer 不动。

## 校验值

| 文件 | SHA-256 |
|---|---|
| `boot-pulse2-r70-full.img` | `5e7fd04b48b7ca74aeca05dc4cd7fa4907aed2ae39b39218c1aa78d8bc83a4fe` |
| `boot-pulse2-r70-small.img` | `2d3d8280e3083d958fd26b8c0ce15ba5b37c4ccfd653b95c298950be4384dba4` |
| `boot-pulse2-r70b-codec-full.img` | `556861c8ac3d4c8d01813d8787277a0e04ca3b16e810d02c5e6e1771c3847101` |
| `boot-pulse2-r70b-codec-small.img` | `8c9409787afc18c443861dee42a1f630dac461cee72f1033dac5d14d7d138f22` |
| `Image.r70` | `03c44cecbb58654191d475b7881690f40efaa941c8608143bce0d1f62c582681` |

完整内核源码、配置和构建脚本见 `source-r70/README.md` 及
`pulse2-r70-source.tar.gz`（SHA-256
`d06c43e8cab0e657d4c0767cf2234345c29e6fb1024364ac51fc03ad7acbd729`）。
