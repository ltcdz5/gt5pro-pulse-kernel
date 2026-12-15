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

# Persist the user's sync/hybrid choice.  The kernel initializes the async
# pool by default; writing 0 here keeps the pool available for a runtime
# switch back to hybrid, without paying for a second boot.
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

profiles=/my_stock/etc/extension
overlay="$MODDIR$profiles"
mkdir -p "$overlay" || exit 0

prepare_profile() {
    local name="$1" rules="$2" stage

    rm -f "$overlay/$name" || return 1
    stage=$(mktemp "$overlay/.${name}.XXXXXX") || return 1
    if awk -f "$MODDIR/$rules" "$profiles/$name" > "$stage" &&
        chmod 0644 "$stage" &&
        mv -f "$stage" "$overlay/$name"; then
        return 0
    fi

    /system/bin/log -t "$TAG" -p w "Unable to prepare profile: $name"
    rm -f "$stage"
    return 1
}

prepare_profile sys_memory_nirvana_config.xml nirvana.awk
prepare_profile sys_osense_memory_config.xml osense.awk
exit 0
