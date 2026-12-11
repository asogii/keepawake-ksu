#!/system/bin/sh
CONF_DIR="/data/adb/keepawake"
if [ -f "$CONF_DIR/.pid" ]; then
  kill "$(cat "$CONF_DIR/.pid")" 2>/dev/null
  sleep 1
fi
pkill -f "keepawake_hold" 2>/dev/null
rm -rf "$CONF_DIR"
