#!/system/bin/sh

MODDIR=${0%/*}
TAG=PulseBgRetention

[ "$(getprop ro.product.model)" = RMX3888 ] || exit 0
[ -f "$MODDIR/vfs.sh" ] || exit 0

. "$MODDIR/vfs.sh"
pulse_ensure_vfs_mount "$MODDIR" "$TAG"
exit 0
