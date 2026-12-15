#!/system/bin/sh

MODDIR=${0%/*}
STATE=/data/adb/pulse-kernel-addon
PIDFILE="$STATE/pulse-reclaim.pid"
memcomp=/sys/kernel/mm/memcomp

[ -w "$memcomp/async_proactive" ] &&
    printf '0\n' > "$memcomp/async_proactive" 2>/dev/null

if [ -f "$PIDFILE" ]; then
    pid=$(cat "$PIDFILE" 2>/dev/null)
    [ -n "$pid" ] && kill "$pid" 2>/dev/null
fi
pkill -f "pulse-reclaim --daemon" 2>/dev/null
rm -rf "$STATE"
rm -rf "$MODDIR/my_stock"

for old in pulse_bg_retention pulse_active_reclaim; do
    marker="/data/adb/modules/$old/.pulse_kernel_addon_disabled"
    if [ -f "$marker" ]; then
        rm -f "$marker" "/data/adb/modules/$old/disable"
    fi
done
