#!/system/bin/sh

MODDIR=${0%/*}
STATE=/data/adb/pulse-kernel-addon
PIDFILE="$STATE/pulse-reclaim.pid"
memcomp=/sys/kernel/mm/memcomp
CONF="$MODDIR/config/reclaim.conf"
OWNER="$memcomp/proactive_owner"
ENABLED="$memcomp/proactive_enabled"
TARGET="$memcomp/proactive_target_pid"

if [ -w "$memcomp/exec_mode" ]; then
    printf 'page\n' > "$memcomp/exec_mode" 2>/dev/null
fi
[ -w "$memcomp/async_proactive" ] &&
    printf '0\n' > "$memcomp/async_proactive" 2>/dev/null

backend=$(sed -n 's/^backend=//p' "$CONF" | head -n 1)
if [ -r "$OWNER" ] && [ "$(cat "$OWNER" 2>/dev/null)" = kernel ]; then
    [ -w "$ENABLED" ] && printf '0\n' > "$ENABLED" 2>/dev/null
    [ -w "$TARGET" ] && printf '0\n' > "$TARGET" 2>/dev/null
    [ -w "$OWNER" ] && printf 'none\n' > "$OWNER" 2>/dev/null
fi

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
