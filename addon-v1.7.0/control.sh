#!/system/bin/sh

MODDIR=${0%/*}
CONF="$MODDIR/config/reclaim.conf"
BIN="$MODDIR/bin/pulse-reclaim"
STATE=/data/adb/pulse-kernel-addon
PIDFILE="$STATE/pulse-reclaim.pid"
memcomp=/sys/kernel/mm/memcomp

set_kernel_proactive() {
    [ -w "$memcomp/async_proactive" ] &&
        printf '%s\n' "$1" > "$memcomp/async_proactive" 2>/dev/null
}

start_daemon() {
    mkdir -p "$STATE"
    set_kernel_proactive 1
    if [ -f "$STATE/reclaim.conf" ]; then
        cp -f "$STATE/reclaim.conf" "$CONF" 2>/dev/null
    else
        cp -f "$CONF" "$STATE/reclaim.conf"
    fi
    if [ -f "$PIDFILE" ]; then
        pid=$(cat "$PIDFILE" 2>/dev/null)
        [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && return 0
    fi
    "$BIN" --daemon --config "$CONF" --state "$STATE" >/dev/null 2>&1 &
}

stop_daemon() {
    set_kernel_proactive 0
    if [ -f "$PIDFILE" ]; then
        pid=$(cat "$PIDFILE" 2>/dev/null)
        [ -n "$pid" ] && kill "$pid" 2>/dev/null
        rm -f "$PIDFILE"
    fi
    pkill -f "pulse-reclaim --daemon" 2>/dev/null
}

set_enabled() {
    sed -i "s/^enabled=.*/enabled=$1/" "$CONF"
    if [ -f "$STATE/reclaim.conf" ]; then
        sed -i "s/^enabled=.*/enabled=$1/" "$STATE/reclaim.conf"
    fi
}

case "$1" in
    enable)
        set_enabled 1
        start_daemon
        echo "enabled=1"
        ;;
    disable)
        set_enabled 0
        stop_daemon
        echo "enabled=0"
        ;;
    start)
        start_daemon
        echo "started"
        ;;
    stop)
        stop_daemon
        echo "stopped"
        ;;
    status)
        "$BIN" --status --state "$STATE"
        ;;
    once)
        "$BIN" --once --config "$CONF" --state "$STATE"
        ;;
    *)
        echo "usage: $0 {enable|disable|start|stop|status|once}"
        exit 2
        ;;
esac
