#!/system/bin/sh

MODDIR=${0%/*}
TAG=PulseBgRetention

[ "$(getprop ro.product.model)" = RMX3888 ] || exit 0

memcomp=/sys/kernel/mm/memcomp
state=/data/adb/pulse-kernel-addon
mkdir -p "$state"

# The standalone module stored the live config in its state directory.
# Adopt it once so the user's current thresholds survive the merge.
if [ ! -f "$state/reclaim.conf" ] &&
    [ -f /data/adb/pulse-active-reclaim/reclaim.conf ]; then
    cp -f /data/adb/pulse-active-reclaim/reclaim.conf \
        "$state/reclaim.conf" 2>/dev/null
fi
if [ ! -f "$state/reclaim.conf" ] &&
    [ -f /data/adb/modules/pulse_active_reclaim/config/reclaim.conf ]; then
    cp -f /data/adb/modules/pulse_active_reclaim/config/reclaim.conf \
        "$state/reclaim.conf" 2>/dev/null
fi

if [ -x /data/adb/modules/pulse_active_reclaim/control.sh ]; then
    /data/adb/modules/pulse_active_reclaim/control.sh stop >/dev/null 2>&1
fi
if [ "$(cat "$memcomp/boot_compressor" 2>/dev/null)" = pending ]; then
    codec=$(cat /data/adb/pulse-memguard/codec 2>/dev/null)
    case "$codec" in
        zstd|lz4) ;;
        *) codec=$(cat "$memcomp/compressor" 2>/dev/null) ;;
    esac
    case "$codec" in
        zstd|lz4)
            if ! printf '%s\n' "$codec" > "$memcomp/boot_compressor"; then
                /system/bin/log -t "$TAG" -p w "Unable to select the saved boot compressor"
            fi
            ;;
    esac
fi

# Apply the saved execution mode early when the dual-sync interface exists.
# Older kernels keep the previous sync/hybrid behaviour.
if [ -w "$memcomp/exec_mode" ]; then
    conf="$state/reclaim.conf"
    [ -f "$conf" ] || conf="$MODDIR/config/reclaim.conf"
    compression=$(sed -n 's/^compression=//p' "$conf" 2>/dev/null | head -n 1)
    if [ "$compression" = async ] &&
        [ "$(cat "$memcomp/async_enabled" 2>/dev/null)" = unavailable ]; then
        compression=sync
    fi
    case "$compression" in
        batch) mode=batch ;;
        async) mode=async ;;
        *) mode=page ;;
    esac
    if ! printf '%s\n' "$mode" > "$memcomp/exec_mode"; then
        /system/bin/log -t "$TAG" -p w "Unable to apply execution mode $mode"
    fi
else
    # Persist the legacy sync/hybrid choice for kernels without exec_mode.
    async=$(cat /data/adb/pulse-memguard/async 2>/dev/null)
    case "$async" in
        0|1) ;;
        *) async=0 ;;
    esac
    if [ -w "$memcomp/async_enabled" ]; then
        if ! printf '%s\n' "$async" > "$memcomp/async_enabled"; then
            /system/bin/log -t "$TAG" -p w "Unable to apply the saved async mode"
        fi
    else
        /system/bin/log -t "$TAG" -p w "memcomp async control is unavailable"
    fi
fi

if [ -r "$MODDIR/profiles.sh" ]; then
    . "$MODDIR/profiles.sh"
    pulse_prepare_profiles "$MODDIR" "$TAG" ||
        /system/bin/log -t "$TAG" -p w "One or more my_stock profiles were not generated"
fi
exit 0
