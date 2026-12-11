#!/system/bin/sh
MODDIR=${0%/*}
nohup /system/bin/sh "$MODDIR/keepawake.sh" </dev/null >/dev/null 2>&1 &
