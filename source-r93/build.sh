#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
toolchain=$(cd -- "${CLANG_BIN:?Set CLANG_BIN to the Android Clang 17.0.2 bin directory}" && pwd)
output=${OUT_DIR:-"$root/out-r93"}
mkdir -p -- "$output"
output=$(cd -- "$output" && pwd)
cp -- "$root/config.pulse2-r93" "$output/.config"

# Apply the incremental patch if the source snapshot does not already include it.
if ! grep -q "zs_obj_write" "$root/kernel/common/mm/zsmalloc.c"; then
	patch -p1 -d "$root/kernel/common" < "$root/patches/0001-zsmalloc-direct-write.patch"
fi

if ! grep -q "kmap_local_page(f_page)" "$root/kernel/common/mm/zsmalloc.c"; then
	patch -p1 -d "$root/kernel/common" < "$root/patches/0002-zsmalloc-freelist-kmap.patch"
fi

if ! grep -q "s_addr = kmap_local_page(s_page)" "$root/kernel/common/mm/zsmalloc.c"; then
	patch -p1 -d "$root/kernel/common" < "$root/patches/0003-zsmalloc-object-copy-kmap.patch"
fi

if ! grep -q "zs_obj_read" "$root/kernel/common/mm/zsmalloc.c"; then
	patch -p1 -d "$root/kernel/common" < "$root/patches/0004-zsmalloc-direct-read-writeback.patch"
fi

export PATH="$toolchain:$PATH"
export ARCH=arm64 LLVM=1
export CC="$toolchain/clang" LD="$toolchain/ld.lld" AR="$toolchain/llvm-ar"
export NM="$toolchain/llvm-nm" OBJCOPY="$toolchain/llvm-objcopy"
export OBJDUMP="$toolchain/llvm-objdump" STRIP="$toolchain/llvm-strip"
export HOSTCC="$toolchain/clang" HOSTLD="$toolchain/ld.lld"
export KCFLAGS=-Wno-error=frame-larger-than
export KBUILD_BUILD_USER=pulse KBUILD_BUILD_HOST=benchmark KBUILD_BUILD_VERSION=93

make -C "$root/kernel/common" O="$output" olddefconfig
make -C "$root/kernel/common" O="$output" -j"${JOBS:-$(nproc)}" Image
