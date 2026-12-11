#!/system/bin/sh
# Install Pulse MemGuard v1.5.0 on RMX3888, then set the sync default.
# Run as root. Does not reboot; reboot separately after reviewing the output.

set -eu

zip=/data/local/tmp/Pulse-MemGuard-v1.5.0.zip
expect=d92c40b1eb58a53f5fd2d26e3e3c1ab8c738698cb55b95fc859c383c7f173eee
state=/data/adb/pulse-memguard
memcomp=/sys/kernel/mm/memcomp

[ "$(id -u)" = 0 ]
[ "$(getprop ro.product.model)" = RMX3888 ]
[ "$(getprop ro.build.display.id)" = 'RMX3888_17.0.0.120(CN01)' ]
[ "$(getprop sys.boot_completed)" = 1 ]
[ "$(getprop ro.boot.slot_suffix)" = _a ]
uname -v | grep -q '^#70 '
[ "$(cat /sys/class/power_supply/battery/capacity)" -ge 30 ]
[ -f "$zip" ]
printf '%s  %s\n' "$expect" "$zip" | sha256sum -c
[ -e "$memcomp/async_enabled" ]

if [ -x /data/adb/ksud ]; then
    ksud=/data/adb/ksud
elif command -v ksud >/dev/null 2>&1; then
    ksud=$(command -v ksud)
else
    echo 'ERROR: ksud not found' >&2
    exit 1
fi

echo "current module: $(grep '^version=' /data/adb/modules/pulse_bg_retention/module.prop 2>/dev/null || echo none)"
echo "current async: $(cat "$memcomp/async_enabled" 2>/dev/null || echo unavailable)"
echo "current compressor: $(cat "$memcomp/compressor" 2>/dev/null || echo unavailable)"

"$ksud" module install "$zip"

mkdir -p "$state"
printf '0\n' > "$state/async"
printf '0\n' > "$memcomp/async_enabled"

echo "installed module: $(grep '^version=' /data/adb/modules/pulse_bg_retention/module.prop 2>/dev/null || echo unknown)"
echo "async now: $(cat "$memcomp/async_enabled")"
echo "async persisted: $(cat "$state/async")"
echo 'REBOOT REQUIRED to run post-fs-data and verify the XML overlays.'
