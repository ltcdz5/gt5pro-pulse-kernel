properties() { '
kernel.string=Pulse2 #20 memcomp test for realme GT5 Pro
do.devicecheck=0
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=1
'; }

running_suffix=$(getprop ro.boot.slot_suffix)
[ -n "$running_suffix" ] ||
    running_suffix=$(grep -o 'androidboot.slot_suffix=[^ ]*' /proc/cmdline 2>/dev/null | cut -d= -f2)
[ -n "$running_suffix" ] ||
    running_suffix=$(getprop ro.boot.slot 2>/dev/null | sed 's/^/_/')
case "$running_suffix" in
    _a) running_slot=0 ;;
    _b) running_slot=1 ;;
    *) running_slot= ;;
esac
BLOCK=/dev/block/by-name/boot
IS_SLOT_DEVICE=1
SLOT_SELECT=active
NO_MAGISK_CHECK=1
NO_VBMETA_PARTITION_PATCH=1
NO_BLOCK_DISPLAY=1
. tools/ak3-core.sh

file_sha256() {
    local checksum
    checksum=$(sha256sum "$1") || return 1
    printf '%s\n' "${checksum%% *}"
}

boot_hal_read() {
    local reply
    reply=$(/system/bin/timeout 4 /system/bin/service call \
        android.hardware.boot.IBootControl/default "$@" 2>/dev/null) || return 1
    printf '%s\n' "$reply" |
        sed -n "s/^Result: Parcel([[:space:]]*00000000[[:space:]]*0000000\([0-9]\)[[:space:]]*'........')$/\1/p"
}

is_oplus_platform() {
    local prop value

    for prop in \
        ro.product.manufacturer \
        ro.product.vendor.manufacturer \
        ro.product.product.manufacturer \
        ro.product.system.manufacturer \
        ro.product.system_ext.manufacturer \
        ro.product.vendor_dlkm.manufacturer \
        ro.vendor.product.manufacturer; do
        value=$(getprop "$prop" 2>/dev/null | tr '[:upper:]' '[:lower:]')
        [ "$value" = "oplus" ] && return 0
    done
    return 1
}

boot_kernel_release() {
    strings "$1" 2>/dev/null |
        sed -n 's/.*Linux version \([^ ]*\).*/\1/p' |
        head -n 1
}

kernel_release_at_least() {
    local release major minor patch

    release=$1
    major=$(printf '%s\n' "$release" | sed -n 's/^\([0-9][0-9]*\)\..*/\1/p')
    minor=$(printf '%s\n' "$release" | sed -n 's/^[0-9][0-9]*\.\([0-9][0-9]*\)\..*/\1/p')
    patch=$(printf '%s\n' "$release" | sed -n 's/^[0-9][0-9]*\.[0-9][0-9]*\.\([0-9][0-9]*\).*/\1/p')
    [ -n "$major" ] && [ -n "$minor" ] && [ -n "$patch" ] || return 1
    [ "$major" -gt 6 ] || {
        [ "$major" -eq 6 ] && [ "$minor" -gt 1 ] || {
            [ "$major" -eq 6 ] && [ "$minor" -eq 1 ] && [ "$patch" -ge 157 ]
        }
    }
}

select_target_slot() {
    local next_slot engine_status merge_state
    local boot_id completed_boot previous_slot ota_completed prefs

    ota_completed=0
    if [ "$(boot_hal_read 3)" != 2 ] || [ "$(boot_hal_read 2)" != "$running_slot" ]; then
        ui_print "Boot HAL unavailable; using the active slot only."
        next_slot=$running_slot
        engine_status=0
        merge_state=0
        target_slot=$running_slot
        return 0
    fi

    engine_status=$(/system/bin/timeout 4 /system/bin/update_engine_client --follow 2>&1 |
        sed -n 's/.*onStatusUpdate([A-Z_]* (\([0-9][0-9]*\)),.*/\1/p' | tail -n 1)
    case "$engine_status" in
        ''|0|6) ;;
        *) abort "Update engine is busy (status $engine_status). Wait for it to finish." ;;
    esac
    merge_state=$(boot_hal_read 4)
    case "$merge_state" in
        0|2) ;;
        3) abort "OTA snapshot merge is in progress. Wait for it to finish." ;;
        *) abort "Could not read a usable OTA snapshot state (${merge_state:-unavailable})." ;;
    esac

    prefs=/data/misc/update_engine/prefs
    boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
    completed_boot=$(cat "$prefs/update-completed-on-boot-id" 2>/dev/null)
    if [ -n "$boot_id" ] && [ "$completed_boot" = "$boot_id" ]; then
        previous_slot=$(cat "$prefs/previous-slot" 2>/dev/null)
        [ "$previous_slot" = "$running_slot" ] ||
            abort "The OTA completion marker does not match the running slot."
        ota_completed=1
    fi

    next_slot=$(boot_hal_read 1)
    case "$next_slot" in
        0|1) ;;
        *) abort "Invalid next boot slot." ;;
    esac
    ui_print "Slot check: running=$running_slot next=$next_slot OTA=${engine_status:-unavailable} snapshot=$merge_state."

    if [ "$next_slot" = "$running_slot" ]; then
        if [ "$engine_status" = 6 ] || [ "$ota_completed" = 1 ]; then
            abort "OTA reports completion, but has not selected a different slot for reboot."
        fi
        [ "$merge_state" = 0 ] ||
            abort "OTA snapshots are still pending on the current boot slot."
        [ "$engine_status" = 0 ] || abort "Could not confirm that update engine is idle."
    else
        [ "$engine_status" = 6 ] ||
            { [ -z "$engine_status" ] && [ "$ota_completed" = 1 ] && [ "$merge_state" = 2 ]; } ||
            abort "The next slot differs, but there's no verified OTA pending reboot."
    fi

    [ "$(boot_hal_read 6 i32 "$next_slot")" = 1 ] ||
        abort "The target slot is not marked bootable."
    target_slot=$next_slot
}

[ "$(id -u)" = 0 ] || abort "Root access is required."
android_release=$(getprop ro.build.version.release)
[ -n "$android_release" ] ||
    android_release=$(getprop ro.build.version.release_or_codename)
[ "$android_release" = 17 ] || abort "Android 17 is required."
ui_print "Android: $android_release"
[ -n "$running_slot" ] || abort "Could not determine the running slot."
is_oplus_platform || abort "Oplus platform was not detected."
ui_print "Oplus platform: detected"
if [ -r /proc/bootconfig ] &&
        ! grep -Eq '^androidboot\.vbmeta\.device_state[[:space:]]*=[[:space:]]*"unlocked"[[:space:]]*$' /proc/bootconfig; then
    ui_print "Warning: bootloader unlock state was not confirmed."
fi

image="$AKHOME/pulse2-boot.img"
size=201326592
expected=daa30fe9de19cb945cc6b8c105faebbdbf01b50c1fc7f52928110f9c1266c41c
stock=1da3cf6101fbd27b11c7fd0c90e2571244a431b16f9fded0f9dd51644811a310
pulse1=78ddecd1742919e91b9af60c37fde0e2776b6061829c3ef496ac7758187b13d3

[ -f "$image" ] && [ "$(stat -c %s "$image")" = "$size" ] || abort "Invalid Pulse2 image size."
[ "$(file_sha256 "$image")" = "$expected" ] || abort "Pulse2 image SHA-256 mismatch."

select_target_slot
if [ "$target_slot" != "$running_slot" ]; then
    SLOT_SELECT=inactive
    BLOCK=/dev/block/by-name/boot
    setup_ak
fi
case "$target_slot" in
    0) partition=/dev/block/by-name/boot_a ;;
    1) partition=/dev/block/by-name/boot_b ;;
esac
[ "$BLOCK" = "$partition" ] || abort "AnyKernel3 and Boot HAL disagree on the target partition."
selected_slot=$target_slot
partition_name=${partition##*/}
if [ "$selected_slot" != "$running_slot" ]; then
    ui_print "OTA ready to reboot. Target: $partition_name."
else
    ui_print "No OTA switch pending. Targeting current slot: $partition_name."
fi

[ -b "$partition" ] || abort "Expected $partition_name partition is missing."
partition_size=$(/system/bin/blockdev --getsize64 "$partition" 2>/dev/null)
if [ -n "$partition_size" ]; then
    ui_print "$partition_name size: $partition_size bytes"
else
    ui_print "Warning: could not read $partition_name size."
fi
current=$(file_sha256 "$partition") || abort "Could not read $partition_name."
target_kernel_release=$(boot_kernel_release "$partition")
ui_print "Target boot Linux: ${target_kernel_release:-unavailable}"
kernel_release_at_least "$target_kernel_release" ||
    abort "Target boot kernel must be Linux 6.1.157 or newer."
case "$current" in
    "$expected") ui_print "Pulse2 #20 is already installed on $partition_name."; exit 0 ;;
    *) ui_print "Warning: $partition_name SHA-256 is $current" ;;
esac

select_target_slot
[ "$target_slot" = "$selected_slot" ] || abort "The boot target changed during verification. Retry installation."
ui_print "Writing Pulse2 #20 to $partition_name..."

if ! /system/bin/dd if="$image" of="$partition" bs=4M conv=fsync ||
   [ "$(file_sha256 "$partition")" != "$expected" ]; then
    abort "$partition_name write/readback failed. Do not reboot until it is restored."
fi
ui_print "Pulse2 #20 installed. $partition_name SHA-256 verified."
