#!/system/bin/sh
# Generate my_stock overlays inside the module tree.
#
# This script never talks to a metamodule. The generated files live under the
# module's top-level my_stock/ tree, so the metamodule must scan that partition.

: "${PULSE_PROFILES_DIR:=/my_stock/etc/extension}"
PULSE_PROFILE_SPECS="sys_memory_nirvana_config.xml:nirvana.awk sys_osense_memory_config.xml:osense.awk"

pulse_profile_log() {
    local tag="$1" level="$2" msg="$3"

    if [ -x /system/bin/log ]; then
        /system/bin/log -t "$tag" -p "$level" "$msg"
    fi
}

pulse_profile_context() {
    local src="$1" dst="$2" ctx

    ctx=$(ls -Z "$src" 2>/dev/null | awk '{ print $1; exit }')
    case "$ctx" in
        u:object_r:*) ;;
        *) return 1 ;;
    esac
    chcon "$ctx" "$dst" 2>/dev/null || return 1
    [ "$(ls -Z "$dst" 2>/dev/null | awk '{ print $1; exit }')" = "$ctx" ]
}

pulse_prepare_profiles() {
    local moddir="$1" tag="${2:-PulseBgRetention}"
    local overlay spec name rules src dst stage rc=0

    overlay="$moddir$PULSE_PROFILES_DIR"
    mkdir -p "$overlay" || return 1

    for spec in $PULSE_PROFILE_SPECS; do
        name=${spec%%:*}
        rules=${spec#*:}
        src="$PULSE_PROFILES_DIR/$name"
        dst="$overlay/$name"

        # A profile this boot cannot verify must not stay in the module tree:
        # a metamodule would mount it exactly like a freshly generated one.
        if [ ! -r "$src" ] || [ ! -r "$moddir/$rules" ]; then
            rm -f "$dst"
            pulse_profile_log "$tag" w "Profile source unavailable: $name"
            rc=1
            continue
        fi

        stage=$(mktemp "$overlay/.${name}.XXXXXX") || { rc=1; continue; }
        if awk -f "$moddir/$rules" "$src" > "$stage" &&
            [ -s "$stage" ] && chmod 0644 "$stage"; then
            pulse_profile_context "$src" "$stage" ||
                pulse_profile_log "$tag" w "SELinux context not copied: $name"
            if mv -f "$stage" "$dst"; then
                continue
            fi
        fi

        rm -f "$stage" "$dst"
        pulse_profile_log "$tag" w "Unable to prepare profile: $name"
        rc=1
    done

    return "$rc"
}
