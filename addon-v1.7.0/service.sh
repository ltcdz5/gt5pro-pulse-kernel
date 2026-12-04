#!/system/bin/sh

MODDIR=${0%/*}
CONF="$MODDIR/config/reclaim.conf"
BIN="$MODDIR/bin/pulse-reclaim"
STATE=/data/adb/pulse-kernel-addon
memcomp=/sys/kernel/mm/memcomp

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
if [ -w "$memcomp/async_proactive" ]; then
    if [ "$enabled" = "1" ]; then
        printf '1\n' > "$memcomp/async_proactive" 2>/dev/null
    else
        printf '0\n' > "$memcomp/async_proactive" 2>/dev/null
    fi
fi
[ "$enabled" = "1" ] || exit 0

if [ -f "$STATE/pulse-reclaim.pid" ]; then
    pid=$(cat "$STATE/pulse-reclaim.pid" 2>/dev/null)
    [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && exit 0
fi

"$BIN" --daemon --config "$CONF" --state "$STATE" >/dev/null 2>&1 &
