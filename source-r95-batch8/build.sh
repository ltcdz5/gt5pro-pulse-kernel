#!/usr/bin/env bash
set -euo pipefail

variant=${1:?usage: build.sh afdo|thinlto SRC OUT CLANG_BIN BASE_CONFIG [PROFILE]}
source_dir=$(realpath "${2:?kernel source}")
output_dir=$(realpath -m "${3:?build output}")
toolchain=$(realpath "${4:?clang bin}")
base_config=$(realpath "${5:?baseline config}")
profile_args=()
case "$variant" in
    afdo)
        profile=$(realpath "${6:?sample profile}")
        test -s "$profile"
        profile_args=("CLANG_AUTOFDO_PROFILE=$profile")
        ;;
    thinlto) test "$#" -eq 5 ;;
    *) exit 2 ;;
esac
test "$source_dir" != "$output_dir"
mkdir -p "$output_dir"
export PATH="$toolchain:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export ARCH=arm64 LLVM=1 LLVM_IAS=1
export CC="${KERNEL_CC:-$toolchain/clang}" HOSTCC="$toolchain/clang"
export KBUILD_BUILD_USER=pulse KBUILD_BUILD_HOST=release
export KBUILD_BUILD_TIMESTAMP='Sat Dec 12 01:10:00 CST 2026'
export KBUILD_DEBUG_PREFIX_MAP="$source_dir"=/usr/src/pulse2-r95-batch8
unset CLANG_AUTOFDO_PROFILE
if [[ "$base_config" != "$output_dir/.config" ]]; then
    cp "$base_config" "$output_dir/.config"
fi
"$source_dir/scripts/config" --file "$output_dir/.config" \
    -e LTO_CLANG_THIN -d LTO_CLANG_FULL -d LTO_NONE -d AUTOFDO_CLANG
if [[ "$variant" == afdo ]]; then
    "$source_dir/scripts/config" --file "$output_dir/.config" -e AUTOFDO_CLANG
    export KBUILD_BUILD_VERSION=95-afdo-sync-batch-union2-test
else
    export KBUILD_BUILD_VERSION=95-nonafdo-sync-batch-union2-test
fi
make -C "$source_dir" O="$output_dir" "${profile_args[@]}" olddefconfig
grep -Fx 'CONFIG_LTO_CLANG_THIN=y' "$output_dir/.config"
if [[ "$variant" == afdo ]]; then
    grep -Fx 'CONFIG_AUTOFDO_CLANG=y' "$output_dir/.config"
else
    grep -Fx '# CONFIG_AUTOFDO_CLANG is not set' "$output_dir/.config"
fi
make -C "$source_dir" O="$output_dir" "${profile_args[@]}" -j"${JOBS:-6}" Image
sha256sum "$output_dir/.config" "$output_dir/vmlinux.symvers" \
    "$output_dir/arch/arm64/boot/Image"
