#!/bin/sh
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
    "$(dirname "$0")/../uninstall.sh" > "$root/uninstall.sh"
chmod +x "$root/uninstall.sh"

printf 'backend=kernel\ncompression=batch\nenabled=1\n' > "$root/config/reclaim.conf"
printf 'kernel\n' > "$root/memcomp/proactive_owner"
printf '1\n' > "$root/memcomp/proactive_enabled"
printf '1234\n' > "$root/memcomp/proactive_target_pid"
printf 'batch\n' > "$root/memcomp/exec_mode"
printf '1\n' > "$root/memcomp/async_proactive"
printf '1\n' > "$root/memcomp/async_enabled"
printf '999999\n' > "$root/state/pulse-reclaim.pid"

"$root/uninstall.sh"

assert_eq "$(cat "$root/memcomp/exec_mode")" page "uninstall exec_mode"
assert_eq "$(cat "$root/memcomp/async_proactive")" 0 "uninstall async_proactive"
assert_eq "$(cat "$root/memcomp/proactive_owner")" none "uninstall owner"
assert_eq "$(cat "$root/memcomp/proactive_enabled")" 0 "uninstall enabled"
assert_eq "$(cat "$root/memcomp/proactive_target_pid")" 0 "uninstall target"
[ ! -d "$root/state" ] || fail "uninstall state directory survived"

rm -f "$root/memcomp/exec_mode"
mkdir -p "$root/state"
printf '999999\n' > "$root/state/pulse-reclaim.pid"
printf 'kernel\n' > "$root/memcomp/proactive_owner"
printf '1\n' > "$root/memcomp/proactive_enabled"
printf '1234\n' > "$root/memcomp/proactive_target_pid"
printf '1\n' > "$root/memcomp/async_proactive"

"$root/uninstall.sh"

[ ! -e "$root/memcomp/exec_mode" ] || fail "legacy uninstall created exec_mode"
assert_eq "$(cat "$root/memcomp/async_proactive")" 0 "legacy uninstall async_proactive"
assert_eq "$(cat "$root/memcomp/proactive_owner")" none "legacy uninstall owner"

echo "UNINSTALL MOCK PASS"
