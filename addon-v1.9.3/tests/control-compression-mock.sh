#!/bin/sh
# Host-only mock: verify backend and compression are independent.
set -eu

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

assert_eq() {
    [ "$1" = "$2" ] || fail "$3: expected '$2', got '$1'"
}

root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT

mkdir -p "$root/config" "$root/state" "$root/memcomp" "$root/bin"
sed \
    -e "s|^memcomp=.*|memcomp=$root/memcomp|" \
    -e "s|^STATE=.*|STATE=$root/state|" \
    -e '1s|.*|#!/bin/sh|' \
    "$(dirname "$0")/../control.sh" > "$root/control.sh"
chmod +x "$root/control.sh"

printf 'none\n' > "$root/memcomp/proactive_owner"
printf '0\n' > "$root/memcomp/proactive_enabled"
printf '0\n' > "$root/memcomp/proactive_target_pid"
printf 'idle\n' > "$root/memcomp/proactive_state"
printf '0\n' > "$root/memcomp/async_proactive"
printf 'requests 0\nfailures 0\nreclaimed_pages 0\nwork_runs 0\n' \
    > "$root/memcomp/proactive_stats"

cat > "$root/bin/pulse-reclaim" <<'EOF'
#!/bin/sh
cmd=$1
while [ $# -gt 0 ]; do
    case "$1" in
        --state)
            STATE=$2
            shift 2
            ;;
        *)
            shift
            ;;
    esac
done
case "$cmd" in
    --daemon)
        echo $$ > "$STATE/pulse-reclaim.pid"
        exec sleep 60
        ;;
    --status)
        echo "daemon=1"
        ;;
    --once)
        echo "once"
        ;;
esac
EOF
chmod +x "$root/bin/pulse-reclaim"

write_conf() {
    backend=$1
    compression=$2
    cat > "$root/state/reclaim.conf" <<EOF
backend=$backend
compression=$compression
enabled=1
EOF
    cp -f "$root/state/reclaim.conf" "$root/config/reclaim.conf"
}

run_case() {
    backend=$1
    compression=$2
    want_backend=$3
    want_compression=$4
    want_async=$5

    rm -f "$root/state/pulse-reclaim.pid"
    printf 'none\n' > "$root/memcomp/proactive_owner"
    printf '0\n' > "$root/memcomp/proactive_enabled"
    printf '0\n' > "$root/memcomp/proactive_target_pid"
    printf '0\n' > "$root/memcomp/async_proactive"
    write_conf "$backend" "$compression"

    "$root/control.sh" start >/dev/null
    status=$("$root/control.sh" status)
    echo "$status" | grep -q "^backend=$want_backend$" ||
        fail "$backend/$compression: backend status"
    echo "$status" | grep -q "^compression=$want_compression$" ||
        fail "$backend/$compression: compression status"
    assert_eq "$(cat "$root/memcomp/async_proactive")" "$want_async" \
        "$backend/$compression async_proactive"

    if [ "$want_backend" = kernel ]; then
        assert_eq "$(cat "$root/memcomp/proactive_owner")" kernel \
            "$backend/$compression owner"
        assert_eq "$(cat "$root/memcomp/proactive_enabled")" 1 \
            "$backend/$compression enabled"
    fi
    if [ "$want_backend" = addon ]; then
        [ -f "$root/state/pulse-reclaim.pid" ] ||
            fail "$backend/$compression: daemon pidfile missing"
    fi

    "$root/control.sh" stop >/dev/null
    assert_eq "$(cat "$root/memcomp/async_proactive")" 0 \
        "$backend/$compression stop async"
    [ ! -f "$root/state/pulse-reclaim.pid" ] ||
        fail "$backend/$compression: daemon pidfile survived stop"
}

run_case kernel sync kernel sync 0
run_case kernel async kernel async 1
run_case addon sync addon sync 0
run_case addon async addon async 1
run_case none async none sync 0

printf 'none\n' > "$root/memcomp/proactive_owner"
printf '0\n' > "$root/memcomp/proactive_enabled"
printf '0\n' > "$root/memcomp/proactive_target_pid"
printf '0\n' > "$root/memcomp/async_proactive"
cat > "$root/state/reclaim.conf" <<'EOF'
backend=kernel
enabled=1
EOF
cp -f "$root/state/reclaim.conf" "$root/config/reclaim.conf"
"$root/control.sh" start >/dev/null
"$root/control.sh" status | grep -q '^compression=sync$' ||
    fail "missing compression key: status"
assert_eq "$(cat "$root/memcomp/async_proactive")" 0 \
    "missing compression key async"
"$root/control.sh" stop >/dev/null

# A config switch to backend=none must still clear a kernel owner left by
# the previous backend.
printf 'none\n' > "$root/memcomp/proactive_owner"
printf '0\n' > "$root/memcomp/proactive_enabled"
printf '0\n' > "$root/memcomp/proactive_target_pid"
printf '0\n' > "$root/memcomp/async_proactive"
write_conf kernel sync
"$root/control.sh" start >/dev/null
assert_eq "$(cat "$root/memcomp/proactive_owner")" kernel "switch test owner before stop"
write_conf none sync
"$root/control.sh" stop >/dev/null
assert_eq "$(cat "$root/memcomp/proactive_owner")" none "switch test owner after stop"
assert_eq "$(cat "$root/memcomp/async_proactive")" 0 "switch test async after stop"

echo "CONTROL COMPRESSION MOCK PASS"
