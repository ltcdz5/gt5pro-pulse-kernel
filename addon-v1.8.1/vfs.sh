#!/system/bin/sh
# Shared NoMount VFS profile generation and mount reconciliation helpers.

: "${PULSE_PROFILES_DIR:=/my_stock/etc/extension}"
PULSE_PROFILE_SPECS="sys_memory_nirvana_config.xml:nirvana.awk sys_osense_memory_config.xml:osense.awk"

PULSE_NM_KIND=""
PULSE_NM_BIN=""

pulse_log_warn() {
    local tag="$1" msg="$2"
    if [ -x /system/bin/log ]; then
        /system/bin/log -t "$tag" -p w "$msg"
    fi
}

pulse_copy_selinux() {
    local src="$1" dst="$2" ctx
    ctx=$(ls -Z "$src" 2>/dev/null | awk '{ print $1; exit }')
    case "$ctx" in
        u:object_r:*) chcon "$ctx" "$dst" 2>/dev/null || true ;;
    esac
}

pulse_find_nomount_cli() {
    local bin

    if [ -n "$PULSE_NM_KIND" ] && [ -n "$PULSE_NM_BIN" ]; then
        return 0
    fi

    # Official maxsteeel/nomount CLI (`nm`).
    if [ ! -f /data/adb/nomount/disable ] && [ ! -f /data/adb/modules/nomount/disable ]; then
        for bin in "${PULSE_NM_CLI:-}" /data/adb/modules/nomount/bin/nm "$(command -v nm 2>/dev/null)"; do
            if [ -n "$bin" ] && [ -x "$bin" ] && "$bin" version >/dev/null 2>&1; then
                PULSE_NM_KIND=nm
                PULSE_NM_BIN="$bin"
                return 0
            fi
        done
    fi

    # NoMount-Suite CLI (`nomount`).
    if [ ! -f /data/adb/nomount/disabled ] && [ ! -f /data/adb/modules/meta-nomount/disable ]; then
        for bin in "${PULSE_NOMOUNT_SUITE_CLI:-}" \
            /data/adb/modules/meta-nomount/bin/arm64-v8a/nomount \
            /data/adb/modules/meta-nomount/bin/nomount \
            "$(command -v nomount 2>/dev/null)"; do
            if [ -n "$bin" ] && [ -x "$bin" ] && "$bin" vfs list >/dev/null 2>&1; then
                PULSE_NM_KIND=suite
                PULSE_NM_BIN="$bin"
                return 0
            fi
        done
    fi

    return 1
}

pulse_vfs_rule_add() {
    local vpath="$1" rpath="$2"
    pulse_find_nomount_cli || return 1
    case "$PULSE_NM_KIND" in
        nm) "$PULSE_NM_BIN" rule add "$vpath" "$rpath" >/dev/null 2>&1 ;;
        suite) "$PULSE_NM_BIN" vfs add "$vpath" "$rpath" >/dev/null 2>&1 ;;
        *) return 1 ;;
    esac
}

pulse_vfs_rule_del() {
    local vpath="$1"
    pulse_find_nomount_cli || return 1
    case "$PULSE_NM_KIND" in
        nm) "$PULSE_NM_BIN" rule del "$vpath" >/dev/null 2>&1 ;;
        suite) "$PULSE_NM_BIN" vfs del "$vpath" >/dev/null 2>&1 ;;
        *) return 1 ;;
    esac
}

pulse_prepare_profiles() {
    local moddir="$1" tag="${2:-PulseBgRetention}"
    local overlay spec name rules src dst stage rc=0

    [ -d "$PULSE_PROFILES_DIR" ] || return 0
    overlay="$moddir$PULSE_PROFILES_DIR"
    mkdir -p "$overlay" || return 1

    for spec in $PULSE_PROFILE_SPECS; do
        name=${spec%%:*}
        rules=${spec#*:}
        src="$PULSE_PROFILES_DIR/$name"
        dst="$overlay/$name"

        if [ ! -r "$src" ] || [ ! -r "$moddir/$rules" ]; then
            pulse_log_warn "$tag" "Missing profile source or rule: $name"
            rc=1
            continue
        fi

        # Drop any active VFS redirection first so awk reads the stock XML.
        if [ -f "$dst" ] && cmp -s "$dst" "$src" 2>/dev/null; then
            pulse_vfs_rule_del "$src" || true
        fi

        stage=$(mktemp "$overlay/.${name}.XXXXXX") || { rc=1; continue; }
        if awk -f "$moddir/$rules" "$src" > "$stage" &&
            chmod 0644 "$stage"; then
            pulse_copy_selinux "$src" "$stage"
            if mv -f "$stage" "$dst"; then
                continue
            fi
        fi

        pulse_log_warn "$tag" "Unable to prepare profile: $name"
        rm -f "$stage"
        rc=1
    done

    return "$rc"
}

pulse_ensure_vfs_mount() {
    local moddir="$1" tag="${2:-PulseBgRetention}"
    local overlay spec name vpath rpath rc=0

    [ -d "$PULSE_PROFILES_DIR" ] || return 0
    overlay="$moddir$PULSE_PROFILES_DIR"

    # Generate overlays on demand if installation or post-fs-data skipped them.
    for spec in $PULSE_PROFILE_SPECS; do
        name=${spec%%:*}
        if [ ! -f "$overlay/$name" ]; then
            pulse_prepare_profiles "$moddir" "$tag" || rc=1
            break
        fi
    done

    for spec in $PULSE_PROFILE_SPECS; do
        name=${spec%%:*}
        vpath="$PULSE_PROFILES_DIR/$name"
        rpath="$overlay/$name"

        [ -f "$rpath" ] && [ -e "$vpath" ] || continue
        cmp -s "$rpath" "$vpath" 2>/dev/null && continue

        if ! pulse_vfs_rule_add "$vpath" "$rpath" ||
            ! cmp -s "$rpath" "$vpath" 2>/dev/null; then
            pulse_log_warn "$tag" "Unable to mount profile via NoMount VFS: $name"
            rc=1
        fi
    done

    return "$rc"
}

pulse_cleanup_vfs_mount() {
    local spec name
    pulse_find_nomount_cli || return 0
    for spec in $PULSE_PROFILE_SPECS; do
        name=${spec%%:*}
        pulse_vfs_rule_del "$PULSE_PROFILES_DIR/$name" || true
    done
}
