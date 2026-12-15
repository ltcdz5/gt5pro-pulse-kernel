#!/bin/sh
set -eu

here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d /tmp/pulse-profiles.XXXXXX)
trap 'rm -rf "$work"' EXIT

mod="$work/mod"
stock="$work/stock"
mkdir -p "$mod" "$stock"
cp "$here/profiles.sh" "$here/nirvana.awk" "$here/osense.awk" "$mod/"
cp "$here/tests/fixtures/sys_memory_nirvana_config.xml" "$stock/"
cp "$here/tests/fixtures/sys_osense_memory_config.xml" "$stock/"

PULSE_PROFILES_DIR="$stock"
export PULSE_PROFILES_DIR
. "$mod/profiles.sh"

overlay="$mod$stock"
nirvana="$overlay/sys_memory_nirvana_config.xml"
osense="$overlay/sys_osense_memory_config.xml"

pulse_prepare_profiles "$mod" TEST || {
    echo 'FAIL first generation returned non-zero'
    exit 1
}
[ -s "$nirvana" ] && [ -s "$osense" ] || {
    echo 'FAIL generated profile missing or empty'
    exit 1
}
cmp -s "$stock/sys_memory_nirvana_config.xml" "$nirvana" && {
    echo 'FAIL nirvana profile was not transformed'
    exit 1
}

cp "$nirvana" "$work/nirvana.first"
cp "$osense" "$work/osense.first"
pulse_prepare_profiles "$mod" TEST || {
    echo 'FAIL second generation returned non-zero'
    exit 1
}
cmp -s "$work/nirvana.first" "$nirvana" || {
    echo 'FAIL nirvana generation is not idempotent'
    exit 1
}
cmp -s "$work/osense.first" "$osense" || {
    echo 'FAIL osense generation is not idempotent'
    exit 1
}

printf '<config name="HIGH_FREE">\n</config>\n' > \
    "$stock/sys_memory_nirvana_config.xml"
if pulse_prepare_profiles "$mod" TEST; then
    echo 'FAIL broken source was accepted'
    exit 1
fi
[ ! -e "$nirvana" ] || {
    echo 'FAIL stale nirvana profile survived a failed generation'
    exit 1
}
[ -s "$osense" ] || {
    echo 'FAIL unrelated profile was removed'
    exit 1
}

rm -f "$stock/sys_osense_memory_config.xml"
if pulse_prepare_profiles "$mod" TEST; then
    echo 'FAIL missing source was accepted'
    exit 1
fi
[ ! -e "$osense" ] || {
    echo 'FAIL stale osense profile survived a missing source'
    exit 1
}

if grep -Eq '(^|[[:space:]])(nm|nomount)[[:space:]]' "$here/profiles.sh"; then
    echo 'FAIL profiles.sh still invokes a metamodule CLI'
    exit 1
fi

echo 'PROFILES MOCK PASS'
