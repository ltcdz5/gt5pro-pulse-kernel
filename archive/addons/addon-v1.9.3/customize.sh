#!/system/bin/sh

set_perm "$MODPATH/bin/pulse-reclaim" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/profiles.sh" 0 0 0644
set_perm "$MODPATH/control.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/webroot/flyme-latin.woff2" 0 0 0644
set_perm "$MODPATH/webroot/flyme-hans.woff2" 0 0 0644

for old in pulse_bg_retention pulse_active_reclaim; do
    if [ -d "/data/adb/modules/$old" ] &&
        [ ! -e "/data/adb/modules/$old/disable" ]; then
        touch "/data/adb/modules/$old/disable"
        touch "/data/adb/modules/$old/.pulse_kernel_addon_disabled"
    fi
done

# Pre-generate overlays for the installer and post-fs-data. post-fs-data
# regenerates and verifies them before the metamodule performs its mount.
if [ "$(getprop ro.product.model)" = RMX3888 ] && [ -r "$MODPATH/profiles.sh" ]; then
    . "$MODPATH/profiles.sh"
    pulse_prepare_profiles "$MODPATH" PulseBgRetention || true
fi
