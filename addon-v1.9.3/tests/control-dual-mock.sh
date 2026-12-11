#!/bin/sh
# Host-only mock: verify page/batch/async execution is independent of backend.
set -eu

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_eq() { [ "$1" = "$2" ] || fail "$3: expected '$2', got '$1'"; }

root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT

mkdir -p "$root/config" "$root/state" "$root/memcomp" "$root/bin"
sed \
    -e "s|^memcomp=.*|memcomp=$root/memcomp|" \
    -e "s|^STATE=.*|STATE=$root/state|" \
    -e '1s|.*|#!/bin/sh|' \
    "$(dirname "$0")/../control.sh" > "$root/control.sh"
chmod +x "$root/control.sh"

reset_memcomp() {
    printf 'none\n' > "$root/memcomp/proactive_owner"
    printf '0\n' > "$root/memcomp/proactive_enabled"
    printf '0\n' > "$root/memcomp/proactive_target_pid"
    printf 'idle\n' > "$root/memcomp/proactive_state"
    printf '0\n' > "$root/memcomp/async_proactive"
    printf '0\n' > "$root/memcomp/async_enabled"
    printf 'page\n' > "$root/memcomp/exec_mode"
    printf 'requests 0\nfailures 0\nreclaimed_pages 0\nwork_runs 0\n' \
        > "$root/memcomp/proactive_stats"
}

cat > "$root/bin/pulse-reclaim" <<'EOF'
#!/bin/sh
cmd=$1
while [ $# -gt 0 ]; do
    case "$1" in
        --state) STATE=$2; shift 2 ;;
        *) shift ;;
    esac
done
case "$cmd" in
    --daemon) echo $$ > "$STATE/pulse-reclaim.pid"; exec sleep 60 ;;
    --status) echo "daemon=1" ;;
    --once) echo "once" ;;
esac
EOF
chmod +x "$root/bin/pulse-reclaim"

write_conf() {
    cat > "$root/state/reclaim.conf" <<EOF
backend=$1
compression=$2
enabled=1
EOF
    cp -f "$root/state/reclaim.conf" "$root/config/reclaim.conf"
}

wait_daemon() {
    i=0
    while [ ! -f "$root/state/pulse-reclaim.pid" ] && [ "$i" -lt 30 ]; do
        sleep 0.1
        i=$((i + 1))
    done
}

run_case() {
    backend=$1 compression=$2 want_backend=$3 want_exec=$4
    rm -f "$root/state/pulse-reclaim.pid"
    reset_memcomp
    write_conf "$backend" "$compression"
    "$root/control.sh" start >/dev/null
    status=$("$root/control.sh" status)
    echo "$status" | grep -q "^backend=$want_backend$" || fail "$backend/$compression backend"
    echo "$status" | grep -q "^execution=$want_exec$" || fail "$backend/$compression execution"
    assert_eq "$(cat "$root/memcomp/exec_mode")" "$want_exec" "$backend/$compression exec_mode"
    if [ "$want_backend" = kernel ]; then
        assert_eq "$(cat "$root/memcomp/proactive_owner")" kernel "$backend/$compression owner"
        assert_eq "$(cat "$root/memcomp/proactive_enabled")" 1 "$backend/$compression enabled"
    fi
    if [ "$want_backend" = addon ]; then
        wait_daemon
        [ -f "$root/state/pulse-reclaim.pid" ] || fail "$backend/$compression daemon pid missing"
    fi
    "$root/control.sh" stop >/dev/null
    assert_eq "$(cat "$root/memcomp/exec_mode")" page "$backend/$compression stop"
    [ ! -f "$root/state/pulse-reclaim.pid" ] || fail "$backend/$compression daemon survived"
}

run_case kernel sync kernel page
run_case kernel batch kernel batch
run_case kernel async kernel async
run_case addon sync addon page
run_case addon batch addon batch
run_case addon async addon async
run_case none async none async

# Runtime setters must update config, sysfs, and backend.
rm -f "$root/state/pulse-reclaim.pid"
reset_memcomp
write_conf kernel sync
"$root/control.sh" start >/dev/null
"$root/control.sh" set-mode batch | grep -q '^execution=batch$' || fail "set-mode output"
assert_eq "$(cat "$root/memcomp/exec_mode")" batch "set-mode sysfs"
grep -q '^compression=batch$' "$root/config/reclaim.conf" || fail "set-mode config"
"$root/control.sh" set-backend addon | grep -q '^backend=addon$' || fail "set-backend output"
assert_eq "$(cat "$root/memcomp/proactive_owner")" none "set-backend owner"
wait_daemon
[ -f "$root/state/pulse-reclaim.pid" ] || fail "set-backend daemon missing"
"$root/control.sh" stop >/dev/null

# A legacy config without a compression key must be upgraded by set-mode.
rm -f "$root/state/pulse-reclaim.pid"
reset_memcomp
cat > "$root/state/reclaim.conf" <<'EOF'
backend=kernel
enabled=1
EOF
cp -f "$root/state/reclaim.conf" "$root/config/reclaim.conf"
"$root/control.sh" start >/dev/null
"$root/control.sh" set-mode batch | grep -q '^execution=batch$' || fail "legacy set-mode output"
grep -q '^compression=batch$' "$root/config/reclaim.conf" || fail "legacy config missing compression"
"$root/control.sh" stop >/dev/null

# Legacy kernel without exec_mode: unsupported batch must not leave config=batch.
rm -f "$root/state/pulse-reclaim.pid"
reset_memcomp
rm -f "$root/memcomp/exec_mode"
write_conf kernel sync
"$root/control.sh" start >/dev/null
if "$root/control.sh" set-mode batch >/dev/null 2>&1; then
    fail "legacy set-mode batch unexpectedly succeeded"
fi
grep -q '^compression=sync$' "$root/config/reclaim.conf" || fail "legacy rollback config"
"$root/control.sh" stop >/dev/null

# Legacy kernel with a saved batch config must fall back to page and keep running.
rm -f "$root/state/pulse-reclaim.pid"
reset_memcomp
rm -f "$root/memcomp/exec_mode"
write_conf kernel batch
"$root/control.sh" start >/dev/null
status=$("$root/control.sh" status)
echo "$status" | grep -q '^execution=page$' || fail "legacy batch fallback execution"
assert_eq "$(cat "$root/memcomp/async_enabled")" 0 "legacy batch fallback async_enabled"
assert_eq "$(cat "$root/memcomp/proactive_owner")" kernel "legacy batch fallback owner"
"$root/control.sh" stop >/dev/null

echo "CONTROL DUAL MOCK PASS"
