#!/system/bin/sh
# Pulse MemGuard v1.5.0 device validation.
# Run as root on RMX3888 after installing the module and rebooting.
# Default is read-only. Pass --toggle to exercise the sync/hybrid switch.

set -u

TOGGLE=0
[ "${1:-}" = "--toggle" ] && TOGGLE=1

MODDIR=/data/adb/modules/pulse_bg_retention
STATE=/data/adb/pulse-memguard
MEMCOMP=/sys/kernel/mm/memcomp
PROFILES=/my_stock/etc/extension
FAIL=0

say() { printf '%s\n' "$*"; }
ok() { say "OK   $*"; }
bad() { say "FAIL $*"; FAIL=1; }
val() { cat "$1" 2>/dev/null; }

say "== identity =="
[ "$(getprop ro.product.model)" = RMX3888 ] && ok "model RMX3888" || bad "model $(getprop ro.product.model)"
say "kernel: $(uname -v)"
say "release: $(uname -r)"

say "== module =="
if [ -f "$MODDIR/module.prop" ]; then
    grep -E '^(id|version|versionCode)=' "$MODDIR/module.prop"
    grep -q '^version=1.5.0$' "$MODDIR/module.prop" && ok "module 1.5.0" || bad "module version"
else
    bad "module not installed"
fi

say "== memcomp =="
say "compressor=$(val "$MEMCOMP/compressor")"
say "boot_compressor=$(val "$MEMCOMP/boot_compressor")"
say "async_enabled=$(val "$MEMCOMP/async_enabled")"
say "async_default_file=$(val "$STATE/async")"
case "$(val "$MEMCOMP/compressor")" in
    lz4)
        # LZ4 has no software async backend; unavailable is the expected
        # sync-only state, not a missing sysfs control.
        [ "$(val "$MEMCOMP/async_enabled")" = unavailable ] && \
            ok "LZ4 sync (async unavailable by design)" || \
            bad "unexpected async state under LZ4"
        ;;
    zstd)
        [ "$(val "$MEMCOMP/async_enabled")" = 0 ] && ok "sync active" || bad "async_enabled is not 0"
        ;;
    *)
        bad "unknown compressor"
        ;;
esac
[ "$(val "$STATE/async")" = 0 ] && ok "sync persisted" || bad "persisted async is not 0"
say "stat=$(val "$MEMCOMP/stat")"
say "events:"
val "$MEMCOMP/events" | head -20

say "== profiles =="
for name in sys_memory_nirvana_config.xml sys_osense_memory_config.xml; do
    if [ -f "$PROFILES/$name" ]; then
        say "$name size=$(wc -c < "$PROFILES/$name")"
        say "  first line: $(head -n 1 "$PROFILES/$name" 2>/dev/null)"
    else
        bad "$name missing"
    fi
done

say "== network =="
for iface in wlan0 rmnet_data0 rmnet_data1 rmnet_data2 rmnet_data3; do
    [ -e "/sys/class/net/$iface" ] && ok "$iface present" || say "INFO $iface absent"
done
say "wlan state: $(val /sys/class/net/wlan0/operstate)"
say "modem: $(getprop persist.sys.oplus.modem.status 2>/dev/null)"

say "== bluetooth =="
lsmod | grep -E '^(btpower|bt_fm_slim|qca_cld3_kiwi_v2|cfg80211|mac80211) ' || bad "bluetooth/wifi modules missing"

say "== kernel errors =="
dmesg | grep -Ei 'memcomp.*(error|fail|warn|bug)|Bad rss-counter|Out of memory|panic|Oops' | tail -20

if [ "$TOGGLE" = 1 ]; then
    say "== toggle test =="
    if [ -w "$MEMCOMP/async_enabled" ] && [ -d "$STATE" ]; then
        printf '1\n' > "$STATE/async"
        printf '1\n' > "$MEMCOMP/async_enabled"
        say "hybrid: sysfs=$(val "$MEMCOMP/async_enabled") file=$(val "$STATE/async")"
        printf '0\n' > "$STATE/async"
        printf '0\n' > "$MEMCOMP/async_enabled"
        say "sync: sysfs=$(val "$MEMCOMP/async_enabled") file=$(val "$STATE/async")"
        [ "$(val "$MEMCOMP/async_enabled")" = 0 ] && [ "$(val "$STATE/async")" = 0 ] && \
            ok "toggle round-trip" || bad "toggle round-trip"
    else
        bad "async control not writable"
    fi
fi

say "== result =="
[ "$FAIL" = 0 ] && say "PASS" || say "FAIL"
exit "$FAIL"
