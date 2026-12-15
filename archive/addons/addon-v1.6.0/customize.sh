#!/system/bin/sh

set_perm "$MODPATH/bin/pulse-reclaim" 0 0 0755
set_perm "$MODPATH/webroot/reclaim-status.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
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
