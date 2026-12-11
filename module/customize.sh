CONF_DIR="/data/adb/keepawake"
mkdir -p "$CONF_DIR"
chmod 700 "$CONF_DIR"

[ ! -f "$CONF_DIR/config.conf" ] && cp "$MODPATH/defaults/config.conf" "$CONF_DIR/config.conf"
[ ! -f "$CONF_DIR/apps.list" ]   && cp "$MODPATH/defaults/apps.list"   "$CONF_DIR/apps.list"

chmod 600 "$CONF_DIR/config.conf" "$CONF_DIR/apps.list"
set_perm "$MODPATH/service.sh"   0 0 0755
set_perm "$MODPATH/keepawake.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/wakehold.dex" 0 0 0444

ui_print "- 配置目录: $CONF_DIR/apps.list 与 config.conf"
