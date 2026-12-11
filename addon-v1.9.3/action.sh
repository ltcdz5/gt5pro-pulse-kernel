#!/system/bin/sh

MODDIR=${0%/*}
CONF="$MODDIR/config/reclaim.conf"
enabled=$(sed -n 's/^enabled=//p' "$CONF" | head -n 1)

if [ "$enabled" = "1" ]; then
    "$MODDIR/control.sh" disable
else
    "$MODDIR/control.sh" enable
fi
"$MODDIR/control.sh" status
