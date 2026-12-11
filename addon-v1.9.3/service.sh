#!/system/bin/sh

MODDIR=${0%/*}
CONF="$MODDIR/config/reclaim.conf"
BIN="$MODDIR/bin/pulse-reclaim"
STATE=/data/adb/pulse-kernel-addon
memcomp=/sys/kernel/mm/memcomp
OWNER="$memcomp/proactive_owner"
ENABLED="$memcomp/proactive_enabled"
TARGET="$memcomp/proactive_target_pid"

[ "$(getprop ro.product.model)" = RMX3888 ] || exit 0
[ -x "$BIN" ] || exit 0
[ -f "$CONF" ] || exit 0

mkdir -p "$STATE"
if [ -f "$STATE/reclaim.conf" ]; then
    cp -f "$STATE/reclaim.conf" "$CONF" 2>/dev/null
else
    cp -f "$CONF" "$STATE/reclaim.conf"
fi

enabled=$(sed -n 's/^enabled=//p' "$CONF" | head -n 1)
if [ "$enabled" != "1" ]; then
    "$MODDIR/control.sh" stop >/dev/null 2>&1
    exit 0
fi

"$MODDIR/control.sh" start >/dev/null 2>&1
