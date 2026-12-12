#!/system/bin/sh

MODDIR=${0%/*}
CONF="$MODDIR/config/reclaim.conf"
BIN="$MODDIR/bin/pulse-reclaim"
STATE=/data/adb/pulse-kernel-addon
PIDFILE="$STATE/pulse-reclaim.pid"
memcomp=/sys/kernel/mm/memcomp
OWNER="$memcomp/proactive_owner"
ENABLED="$memcomp/proactive_enabled"
TARGET="$memcomp/proactive_target_pid"

get_backend() {
    sed -n 's/^backend=//p' "$CONF" | head -n 1
}

has_kernel_backend() {
    [ -w "$OWNER" ] && [ -w "$ENABLED" ] && [ -w "$TARGET" ] &&
        [ -r "$memcomp/proactive_stats" ]
}

resolve_backend() {
    backend=$(get_backend)
    case "$backend" in
        kernel|addon|none)
            printf '%s\n' "$backend"
            ;;
        auto|'')
            if has_kernel_backend; then
                printf 'kernel\n'
            else
                printf 'addon\n'
            fi
            ;;
        *)
            printf 'addon\n'
            ;;
    esac
}

get_compression() {
    sed -n 's/^compression=//p' "$CONF" | head -n 1
}

async_supported() {
    value=$(cat "$memcomp/async_enabled" 2>/dev/null)
    [ -n "$value" ] && [ "$value" != unavailable ]
}

set_compression() {
    for file in "$CONF" "$STATE/reclaim.conf"; do
        [ -f "$file" ] || continue
        if grep -q '^compression=' "$file"; then
            sed -i "s/^compression=.*/compression=$1/" "$file"
        else
            printf 'compression=%s\n' "$1" >> "$file"
        fi
    done
}

resolve_compression() {
    compression=$(get_compression)
    case "$compression" in
        async)
            if async_supported; then
                printf 'async\n'
            else
                printf 'page\n'
            fi
            ;;
        batch)
            printf 'batch\n'
            ;;
        *)
            printf 'page\n'
            ;;
    esac
}

stats_field() {
    awk -v key="$1" '$1 == key { print $2; exit }' \
        "$memcomp/proactive_stats" 2>/dev/null
}

sync_batch_field() {
    awk -v key="$1" '$1 == key { print $2; exit }' \
        "$memcomp/sync_batch" 2>/dev/null
}

set_kernel_proactive() {
    [ -w "$memcomp/async_proactive" ] &&
        printf '%s\n' "$1" > "$memcomp/async_proactive" 2>/dev/null
}

set_exec_mode() {
    configured=$(get_compression)
    if [ "$configured" = async ] && ! async_supported; then
        set_compression sync
    fi
    mode=$(resolve_compression)
    if [ -w "$memcomp/exec_mode" ]; then
        printf '%s\n' "$mode" > "$memcomp/exec_mode" 2>/dev/null && return 0
        return 1
    fi
    # Compatibility with kernels before the dual-sync interface.
    case "$mode" in
        page)
            [ -w "$memcomp/async_enabled" ] &&
                printf '0\n' > "$memcomp/async_enabled" 2>/dev/null
            set_kernel_proactive 0
            ;;
        async)
            [ -w "$memcomp/async_enabled" ] &&
                printf '1\n' > "$memcomp/async_enabled" 2>/dev/null
            set_kernel_proactive 1
            ;;
        batch)
            return 1
            ;;
    esac
}

force_page_mode() {
    if [ -w "$memcomp/exec_mode" ]; then
        printf 'page\n' > "$memcomp/exec_mode" 2>/dev/null && return 0
        return 1
    fi
    [ -w "$memcomp/async_enabled" ] &&
        printf '0\n' > "$memcomp/async_enabled" 2>/dev/null
    set_kernel_proactive 0
    return 0
}

terminate_daemon() {
    if [ -f "$PIDFILE" ]; then
        pid=$(cat "$PIDFILE" 2>/dev/null)
        [ -n "$pid" ] && kill "$pid" 2>/dev/null
        rm -f "$PIDFILE"
    fi
    pkill -f "pulse-reclaim --daemon" 2>/dev/null
}

claim_kernel_role() {
    [ -w "$OWNER" ] && [ -w "$ENABLED" ] || return 1
    if ! printf 'kernel\n' > "$OWNER" 2>/dev/null; then
        # An old Addon daemon may still own the interface during upgrade.
        terminate_daemon
        sleep 1
        if [ "$(cat "$OWNER" 2>/dev/null)" = addon ]; then
            [ -w "$ENABLED" ] && printf '0\n' > "$ENABLED" 2>/dev/null
            [ -w "$TARGET" ] && printf '0\n' > "$TARGET" 2>/dev/null
            [ -w "$OWNER" ] && printf 'none\n' > "$OWNER" 2>/dev/null
        fi
        printf 'kernel\n' > "$OWNER" 2>/dev/null || return 1
    fi
    if ! printf '1\n' > "$ENABLED" 2>/dev/null; then
        printf 'none\n' > "$OWNER" 2>/dev/null
        return 1
    fi
}

start_daemon() {
    mkdir -p "$STATE"
    if [ -f "$STATE/reclaim.conf" ]; then
        cp -f "$STATE/reclaim.conf" "$CONF" 2>/dev/null
    else
        cp -f "$CONF" "$STATE/reclaim.conf"
    fi
    backend=$(resolve_backend)
    if ! set_exec_mode; then
        echo "execution mode unavailable; falling back to page" >&2
        set_compression sync
        force_page_mode || return 1
    fi
    if [ "$backend" = kernel ]; then
        claim_kernel_role
        return $?
    fi
    if [ "$backend" = none ]; then
        return 0
    fi
    if [ -f "$PIDFILE" ]; then
        pid=$(cat "$PIDFILE" 2>/dev/null)
        [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && return 0
    fi
    "$BIN" --daemon --config "$CONF" --state "$STATE" >/dev/null 2>&1 &
}

stop_daemon() {
    if [ -w "$memcomp/exec_mode" ]; then
        printf 'page\n' > "$memcomp/exec_mode" 2>/dev/null
    else
        set_kernel_proactive 0
    fi
    if [ -r "$OWNER" ] && [ "$(cat "$OWNER" 2>/dev/null)" = kernel ]; then
        [ -w "$ENABLED" ] && printf '0\n' > "$ENABLED" 2>/dev/null
        [ -w "$TARGET" ] && printf '0\n' > "$TARGET" 2>/dev/null
        [ -w "$OWNER" ] && printf 'none\n' > "$OWNER" 2>/dev/null
    fi
    terminate_daemon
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
        start_daemon || exit 1
        echo "enabled=1"
        ;;
    disable)
        set_enabled 0
        stop_daemon
        echo "enabled=0"
        ;;
    start)
        if start_daemon; then
            echo "started"
        else
            echo "start failed" >&2
            exit 1
        fi
        ;;
    stop)
        stop_daemon
        echo "stopped"
        ;;
    status)
        backend=$(resolve_backend)
        compression=$(get_compression)
        [ -n "$compression" ] || compression=sync
        if [ "$compression" = async ] && ! async_supported; then
            compression=sync
        fi
        if [ -r "$memcomp/exec_mode" ]; then
            execution=$(cat "$memcomp/exec_mode" 2>/dev/null)
        else
            execution=$(resolve_compression)
            [ "$execution" = batch ] && execution=page
        fi
        if [ "$backend" = kernel ]; then
            echo "backend=kernel"
            echo "execution=$execution"
            echo "compression=$compression"
            owner=$(cat "$OWNER" 2>/dev/null)
            enabled=$(cat "$ENABLED" 2>/dev/null)
            target=$(cat "$TARGET" 2>/dev/null)
            state=$(cat "$memcomp/proactive_state" 2>/dev/null)
            printf 'owner=%s\n' "$owner"
            printf 'enabled=%s\n' "$enabled"
            printf 'target_pid=%s\n' "$target"
            printf 'state=%s\n' "$state"
            if [ "$owner" = kernel ] && [ "$enabled" = 1 ]; then
                printf 'running=1\n'
            else
                printf 'running=0\n'
            fi
            stats=$(cat "$memcomp/proactive_stats" 2>/dev/null)
            requests=$(stats_field requests)
            failures=$(stats_field failures)
            reclaimed=$(stats_field reclaimed_pages)
            work_runs=$(stats_field work_runs)
            printf 'actions=%s\n' "${requests:-0}"
            printf 'effective=%s\n' "$(( ${requests:-0} - ${failures:-0} ))"
            printf 'released_kb=%s\n' "$(( ${reclaimed:-0} * 4 ))"
            printf 'scans=%s\n' "${work_runs:-0}"
            printf 'sync_batches=%s\n' "$(sync_batch_field batches)"
            printf 'sync_pages=%s\n' "$(sync_batch_field pages)"
            printf 'uptime_s=%s\n' "$(awk '{ print int($1) }' /proc/uptime 2>/dev/null)"
            printf '%s\n' "$stats"
        elif [ "$backend" = none ]; then
            echo "backend=none"
            echo "execution=$execution"
            echo "compression=$compression"
        else
            echo "backend=addon"
            echo "execution=$execution"
            echo "compression=$compression"
            "$BIN" --status --state "$STATE"
        fi
        ;;
    set-mode)
        case "${2:-}" in
            sync|page) value=sync ;;
            batch) value=batch ;;
            async)
                if ! async_supported; then
                    echo "async execution removed in this kernel" >&2
                    exit 2
                fi
                value=async
                ;;
            *) echo "usage: $0 set-mode {sync|batch|async}" >&2; exit 2 ;;
        esac
        old=$(get_compression)
        [ -n "$old" ] || old=sync
        set_compression "$value"
        if ! set_exec_mode; then
            set_compression "$old"
            echo "execution=unsupported" >&2
            exit 1
        fi
        printf 'execution=%s\n' "$(resolve_compression)"
        ;;
    set-backend)
        case "${2:-}" in
            auto|kernel|addon|none) value=$2 ;;
            *) echo "usage: $0 set-backend {auto|kernel|addon|none}" >&2; exit 2 ;;
        esac
        sed -i "s/^backend=.*/backend=$value/" "$CONF"
        if [ -f "$STATE/reclaim.conf" ]; then
            sed -i "s/^backend=.*/backend=$value/" "$STATE/reclaim.conf"
        fi
        stop_daemon >/dev/null 2>&1 || true
        start_daemon || exit 1
        echo "backend=$value"
        ;;
    once)
        backend=$(resolve_backend)
        if [ "$backend" = kernel ]; then
            target=$(cat "$TARGET" 2>/dev/null)
            if [ -n "$target" ] && [ "$target" -gt 0 ] 2>/dev/null; then
                printf '1\n' > "$memcomp/proactive_kick"
                echo "kernel kick requested"
            else
                echo "kernel automatic mode: candidate will be selected on pressure"
            fi
        elif [ "$backend" = none ]; then
            echo "backend=none: no proactive controller"
        else
            "$BIN" --once --config "$CONF" --state "$STATE"
        fi
        ;;
    *)
        echo "usage: $0 {enable|disable|start|stop|status|once|set-mode|set-backend}"
        exit 2
        ;;
esac
