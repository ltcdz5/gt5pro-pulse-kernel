import argparse
import hashlib
import shutil
import stat
import subprocess
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

UPSTREAM_COMMIT = "41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1"
IMAGE_SHA256 = "daa30fe9de19cb945cc6b8c105faebbdbf01b50c1fc7f52928110f9c1266c41c"
IMAGE_120_SHA256 = "b36f329561daf3821cbac979faf7798b1059468da8aae145523e791456acb165"
IMAGE_120_22_SHA256 = "9441486eb387752eda4fcdab80315f5f27b46c4bcae2efb8e187caf829f23454"
IMAGE_120_23_SHA256 = "0f5d55420fc221acc2701b917444d4d0c969935a27a0ca005f5380256c4f73b7"
IMAGE_120_24_SHA256 = "7f3bfc179b2c9296f535cd383764d0e9fab4854adc026df2803dec35dc508b49"
IMAGE_120_25_SHA256 = "9911acc8ec5f52816df14342bb906d1d6c9bc00fd02701ddddb1861a999cd361"
IMAGE_120_26_SHA256 = "bb12c3a28b3a0e3d76a0dcbe0957a4ec261d269e7c477456333f7b4f42988754"
IMAGE_120_28_SHA256 = "5349ce8ec6ed1e7020c58aef5c3304845017c3f4d3f8e8a880ad412af9c6b1ba"
IMAGE_120_45_SHA256 = "185949de040f4e7a91d4644dbeb73b3e666dafe5e80ade691bfbfb7c5a99e4d3"
IMAGE_120_46_SHA256 = "3b4d9ffff51ccdfefc008c5954a014120838459ce032fc0314ba09b2d2085403"
IMAGE_120_47_SHA256 = "445160d9f7e1019a54f979ba6145a5d8584f12d3b966f8272e46c31579057850"
IMAGE_120_50_SHA256 = "5127d95ad250143ca76b1533362b84e604ad5df1a45f3899317e4a6388e231a3"
IMAGE_120_51_SHA256 = "159ba11c622de627480eb649d84939a28e34bf069265121507b663e3ecb3a25d"
IMAGE_120_52_SHA256 = "dcacd6cf1707f895f281d70858b55fb6ba2a473a77e9af7dcf8700b8a72541a1"
IMAGE_120_66_INITIAL_SHA256 = "a027d3bf2076c28360a17a7b9c363921c69defdbe6afcfed77d99eb2a30edfc6"
IMAGE_120_66_SHA256 = "10dbf2f66f171c52b528c6a11ac74352b61b5f9b3503cc1bcf794b16231e32db"
IMAGE_120_68_SHA256 = "0c246876ff40cf2a3c9f95e0918366c6afe5d24d17cb232c3e211eddb4f2637b"
IMAGE_120_69_SHA256 = "2df5d10b9a97fc948b8c8178f429ebc726663382eb09e8a33836a3b1a9de5fdd"
IMAGE_120_70_SHA256 = "5e7fd04b48b7ca74aeca05dc4cd7fa4907aed2ae39b39218c1aa78d8bc83a4fe"
IMAGE_120_70B_SHA256 = "556861c8ac3d4c8d01813d8787277a0e04ca3b16e810d02c5e6e1771c3847101"
IMAGE_120_73_SHA256 = "a0e6304a740c1f5d0d87286464100fe4a7b5961bd5df5d7d36427738e967110a"
IMAGE_120_90_SHA256 = "22d25086efa4c3af838066ae14282092118ffe61ed877c2cf1f434d7e1ee4908"
IMAGE_120_91_SHA256 = "2d55e7b0a33fa671ee8519378cf7645055fa4498f0201bc0983b288268efdc88"
PULSE2_120_HISTORY = [
    "821b12d60dcdb456c3afff2679e01de40029c32119cf26af8508fedea61c8e78",
    "ee1440d0590a567f580208afa392f7e489cb47f89bb7789319233a490661e345",
    "00bd62f24a7fe4f687f52e043bba8fde62ae0d235f7e4ba9abac93041a2ccd78",
    "e4d4e01f4821da6309ee46a17ed84203fa5cf2e4222a2872dc42edaef5b462d9",
    "e1fdbcf8b1b5ac3d31a6a77da52c23b634428451b01afca69d1aa7ae4eebc0d5",
    "fc66f523cc6f7338256936e41a0e28cb3ee5b7517250e03028f1b13f79cd0677",
    "42cb9550d427d30f28492834db42d60826f2fd4b24028906f28690aeb0334988",
    "e9a845a3feca1263e5eb1cd3038d0a25cad46156de95eef3a058de9e93103231",
    "a8312f4aeac217453fa32fd53e1b1278ec65734d3509b5bea033d85f4aec5b5a",
]
STOCK_120_SHA256 = "240ffe35e8c2847c0eaf0cc1cb81c665e8a587c140e0db01373fdfde989ef828"
IMAGE_SIZE = 201326592
UPSTREAM_FILES = {
    "META-INF/com/google/android/update-binary": 0o755,
    "META-INF/com/google/android/updater-script": 0o644,
    "tools/ak3-core.sh": 0o755,
    "tools/busybox": 0o755,
    "LICENSE": 0o644,
}


def file_sha256(file):
    with file.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def git_blob(repo, name):
    return subprocess.check_output(
        ["git", "-C", str(repo), "show", f"{UPSTREAM_COMMIT}:{name}"]
    )


def upstream_blob(source, name):
    """Read a pinned upstream file from a git tree or from an earlier AK3 zip."""
    if source.suffix.lower() == ".zip":
        with ZipFile(source) as archive:
            return archive.read(name)
    return git_blob(source, name)


def zip_entry(name, mode):
    entry = ZipInfo(name)
    entry.create_system = 3
    entry.external_attr = (stat.S_IFREG | mode) << 16
    entry.compress_type = ZIP_DEFLATED
    return entry


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("anykernel3", type=Path,
                        help="AnyKernel3 git tree, or an earlier Pulse2 AK3 zip")
    parser.add_argument("boot_image", type=Path)
    parser.add_argument("output", type=Path)
    profiles = parser.add_mutually_exclusive_group()
    profiles.add_argument("--firmware-120", dest="build", action="store_const", const=21)
    profiles.add_argument("--firmware-120-22", dest="build", action="store_const", const=22)
    profiles.add_argument("--firmware-120-23", dest="build", action="store_const", const=23)
    profiles.add_argument("--firmware-120-24", dest="build", action="store_const", const=24)
    profiles.add_argument("--firmware-120-25", dest="build", action="store_const", const=25)
    profiles.add_argument("--firmware-120-26", dest="build", action="store_const", const=26)
    profiles.add_argument("--firmware-120-28", dest="build", action="store_const", const=28)
    profiles.add_argument("--firmware-120-45", dest="build", action="store_const", const=45)
    profiles.add_argument("--firmware-120-46", dest="build", action="store_const", const=46)
    profiles.add_argument("--firmware-120-47", dest="build", action="store_const", const=47)
    profiles.add_argument("--firmware-120-50", dest="build", action="store_const", const=50)
    profiles.add_argument("--firmware-120-51", dest="build", action="store_const", const=51)
    profiles.add_argument("--firmware-120-52", dest="build", action="store_const", const=52)
    profiles.add_argument("--firmware-120-66", dest="build", action="store_const", const=66)
    profiles.add_argument("--firmware-120-68", dest="build", action="store_const", const=68)
    profiles.add_argument("--firmware-120-69", dest="build", action="store_const", const=69)
    profiles.add_argument("--firmware-120-70", dest="build", action="store_const", const=70)
    profiles.add_argument("--firmware-120-70b", dest="build", action="store_const", const=700)
    profiles.add_argument("--firmware-120-90", dest="build", action="store_const", const=90)
    profiles.add_argument("--firmware-120-91", dest="build", action="store_const", const=91)
    parser.set_defaults(build=20)
    args = parser.parse_args()
    raw_build = args.build
    display_version = "70b" if raw_build == 700 else str(raw_build)
    args.build = 70 if raw_build == 700 else raw_build
    if args.boot_image.stat().st_size != IMAGE_SIZE:
        parser.error("Expected a complete 192 MiB Pulse2 boot image")
    expected = {
        20: IMAGE_SHA256,
        21: IMAGE_120_SHA256,
        22: IMAGE_120_22_SHA256,
        23: IMAGE_120_23_SHA256,
        24: IMAGE_120_24_SHA256,
        25: IMAGE_120_25_SHA256,
        26: IMAGE_120_26_SHA256,
        28: IMAGE_120_28_SHA256,
        45: IMAGE_120_45_SHA256,
        46: IMAGE_120_46_SHA256,
        47: IMAGE_120_47_SHA256,
        50: IMAGE_120_50_SHA256,
        51: IMAGE_120_51_SHA256,
        52: IMAGE_120_52_SHA256,
        66: IMAGE_120_66_SHA256,
        68: IMAGE_120_68_SHA256,
        69: IMAGE_120_69_SHA256,
        70: IMAGE_120_70_SHA256,
        700: IMAGE_120_70B_SHA256,
        90: IMAGE_120_90_SHA256,
        91: IMAGE_120_91_SHA256,
    }[raw_build]
    if file_sha256(args.boot_image) != expected:
        parser.error("Input does not match the selected Pulse2 firmware profile")

    files = {
        name: (upstream_blob(args.anykernel3, name), mode)
        for name, mode in UPSTREAM_FILES.items()
    }
    source_dir = Path(__file__).resolve().parent
    installer = (source_dir / "anykernel.sh").read_text(encoding="utf-8")
    readme = (source_dir / "README.md").read_text(encoding="utf-8")
    if args.build >= 21:
        if args.build in (45, 46, 47, 50, 51, 52, 66, 68, 69, 70, 90, 91):
            accepted_boots = '    "$stock"|"$pulse1"'
            accepted_boots += ''.join(f'|"{h}"' for h in PULSE2_120_HISTORY)
            if args.build >= 46:
                accepted_boots += f'|"{IMAGE_120_45_SHA256}"'
            if args.build >= 47:
                accepted_boots += f'|"{IMAGE_120_46_SHA256}"'
            if args.build >= 50:
                accepted_boots += f'|"{IMAGE_120_47_SHA256}"'
            if args.build >= 51:
                accepted_boots += f'|"{IMAGE_120_50_SHA256}"'
            if args.build >= 52:
                accepted_boots += f'|"{IMAGE_120_51_SHA256}"'
            if args.build >= 66:
                accepted_boots += f'|"{IMAGE_120_52_SHA256}"|"{IMAGE_120_66_INITIAL_SHA256}"'
            if args.build >= 68:
                accepted_boots += f'|"{IMAGE_120_66_SHA256}"'
            if args.build >= 69:
                accepted_boots += f'|"{IMAGE_120_68_SHA256}"'
            if args.build >= 70:
                accepted_boots += f'|"{IMAGE_120_69_SHA256}"'
            if raw_build in (700, 90, 91):
                accepted_boots += f'|"{IMAGE_120_70_SHA256}"'
            if raw_build in (90, 91):
                accepted_boots += f'|"{IMAGE_120_70B_SHA256}"|"{IMAGE_120_73_SHA256}"'
            if raw_build == 91:
                accepted_boots += f'|"{IMAGE_120_90_SHA256}"'
            accepted_boots += ') ;;'
            requirement = (
                "the stock RMX3888_17.0.0.120(CN01) boot or a previous Pulse2 "
                "build for that firmware"
            )
            readme_requirement = (
                "实机采集并核对过的 `.120` 原厂 boot 或该固件对应的历史 Pulse2 版本"
            )
        elif args.build == 28:
            accepted_boots = '    "$stock"|"$previous"|"$previous_test"|"$previous_combined"|"$previous_shmem_fix"|"$previous_panic_fix"|"$previous_migrate_fix") ;;'
            requirement = "the stock RMX3888_17.0.0.120(CN01) boot or Pulse2 #21 through #26 for that firmware"
            readme_requirement = "实机采集并核对过的 `.120` 原厂 boot 或该固件对应的 Pulse2 `#21` 至 `#26`"
        elif args.build == 26:
            accepted_boots = '    "$stock"|"$previous"|"$previous_test"|"$previous_combined"|"$previous_shmem_fix"|"$previous_panic_fix") ;;'
            requirement = "the stock RMX3888_17.0.0.120(CN01) boot or Pulse2 #21 through #25 for that firmware"
            readme_requirement = "实机采集并核对过的 `.120` 原厂 boot 或该固件对应的 Pulse2 `#21` 至 `#25`"
        elif args.build == 25:
            accepted_boots = '    "$stock"|"$previous"|"$previous_test"|"$previous_combined"|"$previous_shmem_fix") ;;'
            requirement = "the stock RMX3888_17.0.0.120(CN01) boot or Pulse2 #21/#22/#23/#24 for that firmware"
            readme_requirement = "实机采集并核对过的 `.120` 原厂 boot 或该固件对应的 Pulse2 `#21` / `#22` / `#23` / `#24`"
        elif args.build == 24:
            accepted_boots = '    "$stock"|"$previous"|"$previous_test"|"$previous_combined") ;;'
            requirement = "the stock RMX3888_17.0.0.120(CN01) boot or Pulse2 #21/#22/#23 for that firmware"
            readme_requirement = "实机采集并核对过的 `.120` 原厂 boot 或该固件对应的 Pulse2 `#21` / `#22` / `#23`"
        elif args.build == 23:
            accepted_boots = '    "$stock"|"$previous"|"$previous_test") ;;'
            requirement = "the stock RMX3888_17.0.0.120(CN01) boot or Pulse2 #21/#22 for that firmware"
            readme_requirement = "实机采集并核对过的 `.120` 原厂 boot 或该固件对应的 Pulse2 `#21` / `#22`"
        elif args.build == 22:
            accepted_boots = '    "$stock"|"$previous") ;;'
            requirement = "the stock RMX3888_17.0.0.120(CN01) boot or Pulse2 #21 for that firmware"
            readme_requirement = "实机采集并核对过的 `.120` 原厂 boot 或该固件对应的 Pulse2 `#21`"
        else:
            accepted_boots = '    "$stock") ;;'
            requirement = "the stock RMX3888_17.0.0.120(CN01) boot"
            readme_requirement = "实机采集并核对过的 `.120` 原厂 boot"
        substitutions = {
            f"expected={IMAGE_SHA256}": f"expected={expected}",
            "stock=1da3cf6101fbd27b11c7fd0c90e2571244a431b16f9fded0f9dd51644811a310": f"stock={STOCK_120_SHA256}",
            '    "$stock"|"$pulse1") ;;': accepted_boots,
            "Pulse2 #20 requires its original firmware boot or Pulse1. Use a build for the target firmware.": (
                f"Pulse2 #{display_version} requires {requirement}."
            ),
        }
        if 22 <= args.build < 45:
            previous_images = f"previous={IMAGE_120_SHA256}"
            if args.build >= 23:
                previous_images += f"\nprevious_test={IMAGE_120_22_SHA256}"
            if args.build >= 24:
                previous_images += f"\nprevious_combined={IMAGE_120_23_SHA256}"
            if args.build >= 25:
                previous_images += f"\nprevious_shmem_fix={IMAGE_120_24_SHA256}"
            if args.build >= 26:
                previous_images += f"\nprevious_panic_fix={IMAGE_120_25_SHA256}"
            if args.build >= 28:
                previous_images += f"\nprevious_migrate_fix={IMAGE_120_26_SHA256}"
            substitutions["pulse1=78ddecd1742919e91b9af60c37fde0e2776b6061829c3ef496ac7758187b13d3"] = (
                previous_images
            )
        for original, replacement in substitutions.items():
            count = installer.count(original)
            if count == 1:
                installer = installer.replace(original, replacement)
            elif original == '    "$stock"|"$pulse1") ;;' and \
                    'Warning: $partition_name SHA-256 is $current' in installer:
                continue
            elif original.startswith("Pulse2 #20 requires") and \
                    'Target boot Linux:' in installer:
                continue
            else:
                raise SystemExit("Unexpected installer template for firmware .120")
        installer = installer.replace("#20", f"#{display_version}")
        readme = readme.replace("`#20`", f"`#{display_version}`").replace(
            "对应的 ColorOS 17 固件", "ColorOS `RMX3888_17.0.0.120(CN01)` 固件"
        ).replace(
            "这个版本对应的原厂 boot 或 Pulse1", readme_requirement
        ).replace(
            "此前实机刷入开机的完整 boot 镜像",
            "基于 `.120` 原厂 boot 重打包的候选镜像，已完成静态校验，待真机验证",
        )
        if args.build >= 22:
            reclaim_note = ""
            if args.build >= 23:
                reclaim_note = "修复 6.1 中 tmpfs 压缩后原页释放未计入回收进度的问题。"
            if args.build >= 24:
                reclaim_note += "tmpfs 回读会等压缩条目发布后再分配新页，避免高压下反复分配和重试。"
            if args.build >= 25:
                reclaim_note += "修复匿名页回滚时尝试对无效页表项取锁而导致的内核 panic。"
            if args.build >= 26:
                reclaim_note += "把 memcomp 的页归属交接放回 6.1 匿名页迁移主路径、修正 mincore 的空页表指针解引用，并改用逐页判定 userfaultfd 移动的独占性。"
            if args.build >= 28:
                reclaim_note += "把 shmem 换出用量按字节和 order 计数、去掉 mmap_lock 下等待缓存发布的阻塞点，并修掉异步批次 queue_work() 失败时 pending 永久多 1 的竞态。"
            if args.build >= 45:
                reclaim_note += (
                    "本轮修复 tmpfs 边界页发布等待、普通页解除映射失败分支、"
                    "SSG 请求的 blkg 生命周期、F2FS 固定输出索引的负索引、"
                    "alarm 过期负差值、唤醒锁超时语义、UFS 电源模式读取失败，"
                    "以及 TCP Brutal 切换拥塞控制后的 sk_prot 还原。"
                )
            if args.build >= 46:
                reclaim_note += (
                    "本版把软件异步压缩仅用于 kswapd 后台回收，"
                    "前台直接回收（含 memcg 定向回收、MADV_PAGEOUT）改为同步内联压缩，"
                    "消除前台等待异步 worker 的延迟尾巴。"
                )
            if args.build >= 47:
                reclaim_note += (
                    "本版把后台回收收尾阶段、没有重叠机会的尾批改为同步存储，"
                    "减少 kswapd 的无效等批。"
                )
            if args.build == 50:
                reclaim_note += "本版支持运行时切换 Zstd 和 LZ4、切换后台异步策略。"
            if args.build == 51:
                reclaim_note += "压缩算法由 MemGuard 保存，下次启动时应用。后台异步开关保持即时生效。"
            if args.build == 52:
                reclaim_note += (
                    "本版只把内核内的 Zstd 库由 1.5.7 升到 1.6.0，压缩率与回读耗时和 1.5.7 持平，"
                    "memcomp 机制、回收策略和导出符号表除 zstd_* 外均未改变。"
                )
            readme = readme.replace(
                "是首个 memcomp 测试版。",
                "是 memcomp 后续测试版，默认开启匿名页异步批量压缩及 shmem/tmpfs 压缩。"
                "Zstd 在没有异步压缩驱动时由内核工作队列处理批次。"
                "可用 `memcomp.async=0` 和 `memcomp.shmem=0` 分别关闭以做对照。"
                f"{reclaim_note}两条路径的稳定性与保活效果待真机测试。",
            )
        if args.build == 47:
            readme = readme.replace(
                "两条路径的稳定性与保活效果待真机测试。",
                "`#47` 已通过离线对照和一轮 60 应用保活实测；深睡和能效仍需专项验证。",
            ).replace(
                "候选镜像，已完成静态校验，待真机验证",
                "镜像；该镜像已在 RMX3888 `_a` 槽完成写入和真重启验收",
            )
        if args.build == 50:
            readme = readme.replace(
                "两条路径的稳定性与保活效果待真机测试。",
                "`#50` 已完成真机启动和算法切换验收，保活和长时间稳定性待测。",
            ).replace(
                "候选镜像，已完成静态校验，待真机验证",
                "镜像；已通过 `dd` 写入 RMX3888 `_a` 槽并完成重启验收，AK3 已离线检查",
            )
        if args.build == 51:
            readme = readme.replace(
                "两条路径的稳定性与保活效果待真机测试。",
                "`#51` 已完成真机启动、匿名页回读和应用转场测试。长期稳定性和保活待测。",
            ).replace(
                "候选镜像，已完成静态校验，待真机验证",
                "镜像；已通过 `dd` 写入 RMX3888 `_a` 槽并完成重启验收，AK3 已离线检查",
            )
        if args.build == 52:
            readme = readme.replace(
                "两条路径的稳定性与保活效果待真机测试。",
                "`#52` 已完成真机启动、网络、512 MiB 混合样本压缩回读和应用转场测试。长期稳定性和能效待测。",
            ).replace(
                "候选镜像，已完成静态校验，待真机验证",
                "镜像；已通过 `dd` 写入 RMX3888 `_a` 槽并完成重启验收，AK3 已离线检查",
            )
        if args.build == 66:
            readme = readme.replace(
                "两条路径的稳定性与保活效果待真机测试。",
                "`#66` 维护版包含 tmpfs 边界页与 memcg ID 锁修复。首版真机记录与维护版验证分开列出，详见预发布。",
            ).replace(
                "候选镜像，已完成静态校验，待真机验证",
                "维护镜像；AK3 已离线检查，支持覆盖 #66 首版",
            )
        if args.build == 69:
            readme = readme.replace(
                "两条路径的稳定性与保活效果待真机测试。",
                "`#69` 在紧急 kswapd 回收时使用同步压缩，轻压后台保留异步；"
                "QEMU 配对测试 P99 降低 12–30%，CPU 代价约 -0.2% 到 +5.9%。"
                "真机长时间稳定性和能效尚未实测。",
            ).replace(
                "候选镜像，已完成静态校验，待真机验证",
                "测试镜像；AK3 已离线检查，支持覆盖 #68",
            )
        if args.build == 70:
            readme = readme.replace(
                "两条路径的稳定性与保活效果待真机测试。",
                "`#70` 拆分 Zstd 编码与解码工作区；回收策略和算法参数保持 #69 不变。",
            ).replace(
                "候选镜像，已完成静态校验，待真机验证",
                "测试镜像；已通过 `dd` 写入 RMX3888 `_a` 槽并重启，AK3 已离线检查",
            )
        if raw_build == 700:
            readme = readme.replace("#70", "#70b")
        if raw_build == 90:
            installer = installer.replace(
                '    [ "$(boot_hal_read 6 i32 "$next_slot")" = 1 ] ||',
                '    [ "$running_slot" = 0 ] && [ "$next_slot" = 0 ] ||\n'
                '        abort "Pulse2 #90 candidate installs only to the current boot_a slot."\n\n'
                '    [ "$(boot_hal_read 6 i32 "$next_slot")" = 1 ] ||',
            )
            readme = (
                "# Pulse2 #90 · 本地日用测试候选\n\n"
                "仅适用于已解锁的真我 GT5 Pro（RMX3888），固件 `RMX3888_17.0.0.120(CN01)`。"
                "在 Android 内用支持 AnyKernel3 的 root 工具安装。仅支持当前槽为 `_a` 且 OTA 空闲时写入 `boot_a`；"
                "不支持 OTA 待重启切槽安装，不自动备份。请先准备原有完整 boot。\n\n"
                "支持从匹配的 `.120` 原厂 boot、#73 和白名单内的历史 Pulse2 升级。"
                "同一镜像重复安装会提示已安装，未知镜像会被拒绝。写入后回读校验；失败后不要重启。\n\n"
                "内核启动兜底算法为 Zstd；MemGuard 已保存的配置会覆盖它。"
                "在 MemGuard 选 Zstd（重启生效）及混合异步（后台 kswapd 异步，直接回收仍同步）。"
                "保留 Zstd 全同步开关。LZ4 不提供异步。ZIP 不安装或重置 MemGuard。\n\n"
                "本镜像为离线验证候选，安装器已离线核对，尚未宣称通过真机启动或长期稳定性验证。"
                "包含从底包继承的 AVB 元数据，不是原厂签名镜像。仅供个人测试。\n\n"
                "安装模板：osm0sis/AnyKernel3，提交 `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1`；许可证随包附带。\n"
            )
        if raw_build == 91:
            readme = (
                "# Pulse2 #91 · 本地日用测试候选\n\n"
                "适用于 Android 17 的 Oplus/OPPO 平台设备。"
                "在 Android root 工具或兼容 AnyKernel3 的 Kernel Flasher/Recovery 中安装，按当前槽写入 `boot`。"
                "不自动备份。请先准备原有完整 boot。\n\n"
                "安装器检查 Oplus 厂商属性、Android 17 和待写入 boot 内核版本不低于 Linux 6.1.157。"
                "当前 boot 的 SHA-256 只作为提示，不再限制原厂 boot 或其他历史 boot 变体。"
                "分区容量只拒绝小于镜像的情况，容量不同会显示警告。写入后回读校验；失败后不要重启。\n\n"
                "内核启动兜底算法为 Zstd；MemGuard 已保存的配置会覆盖它。"
                "在 MemGuard 选 Zstd（重启生效）及混合异步（后台 kswapd 异步，直接回收仍同步）。"
                "保留 Zstd 全同步开关。LZ4 不提供异步。ZIP 不安装或重置 MemGuard。\n\n"
                "#91 新增 Memcomp 主动回收异步执行：cgroup v2 `memory.reclaim` 可以复用现有异步压缩批次，"
                "由配套 Pulse Kernel Addon 1.7.0 在主动回收启停时自动开关 "
                "`/sys/kernel/mm/memcomp/async_proactive`。"
                "写 0 或停用 Addon 主动回收会立即退回同步路径。\n\n"
                "本镜像为离线验证候选，安装器已离线核对，尚未宣称通过真机启动或长期稳定性验证。"
                "包含从底包继承的 AVB 元数据，不是原厂签名镜像。仅供个人测试。\n\n"
                "安装模板：osm0sis/AnyKernel3，提交 `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1`；许可证随包附带。\n"
            )
    files["anykernel.sh"] = (installer.encode("utf-8"), 0o755)
    files["README.zh-CN.md"] = (readme.encode("utf-8"), 0o644)

    with ZipFile(args.output, "x", compression=ZIP_DEFLATED) as archive:
        for name, (content, mode) in files.items():
            archive.writestr(zip_entry(name, mode), content)
        with args.boot_image.open("rb") as image:
            with archive.open(zip_entry("pulse2-boot.img", 0o644), "w") as target:
                shutil.copyfileobj(image, target, 1024 * 1024)

    with ZipFile(args.output) as archive:
        if archive.namelist() != [*files, "pulse2-boot.img"] or archive.testzip() is not None:
            raise SystemExit("ZIP validation failed")
        with archive.open("pulse2-boot.img") as image:
            if hashlib.file_digest(image, "sha256").hexdigest() != expected:
                raise SystemExit("ZIP payload SHA-256 mismatch")

    print(f"{args.output} ({args.output.stat().st_size} bytes)")
    print(f"SHA-256 {file_sha256(args.output)}")


if __name__ == "__main__":
    main()
