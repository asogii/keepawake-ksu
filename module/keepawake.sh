#!/system/bin/sh
MODDIR=${0%/*}
DEX_FILE="$MODDIR/wakehold.dex"
CONF_DIR="/data/adb/keepawake"
CONF_FILE="$CONF_DIR/config.conf"
APPS_FILE="$CONF_DIR/apps.list"
PID_FILE="$CONF_DIR/.pid"
LOAD_STAMP="$CONF_DIR/.loaded"
FIFO="$CONF_DIR/.run.fifo"

mkdir -p "$CONF_DIR"
chmod 700 "$CONF_DIR"
[ ! -f "$CONF_FILE" ] && [ -f "$MODDIR/defaults/config.conf" ] && cp "$MODDIR/defaults/config.conf" "$CONF_FILE"
[ ! -f "$APPS_FILE" ] && [ -f "$MODDIR/defaults/apps.list" ]   && cp "$MODDIR/defaults/apps.list"   "$APPS_FILE"

while [ "$(getprop sys.boot_completed)" != "1" ]; do
  sleep 2
done

# 单实例保护
if [ -f "$PID_FILE" ]; then
  old_pid=$(cat "$PID_FILE" 2>/dev/null)
  if [ -n "$old_pid" ] && [ "$old_pid" != "$$" ] && kill -0 "$old_pid" 2>/dev/null; then
    kill "$old_pid" 2>/dev/null
    sleep 1
  fi
fi
pkill -f "keepawake_hold" 2>/dev/null
echo "$$" > "$PID_FILE"

CR=$(printf '\r')
LOCK_FLAGS=6
LOCK_TAG="keepawake:dim"
APPS=" "

in_whitelist=0
HOLD_PID=""
LOGCAT_PID=""

load_config() {
  LOCK_FLAGS=6
  LOCK_TAG="keepawake:dim"
  [ -f "$CONF_FILE" ] && . "$CONF_FILE"
  case "$LOCK_FLAGS" in 6|10) ;; *) LOCK_FLAGS=6 ;; esac

  APPS=" "
  if [ -f "$APPS_FILE" ]; then
    while IFS= read -r _line || [ -n "$_line" ]; do
      _line=${_line%%#*}
      _line=${_line%"$CR"}
      set -- $_line
      [ -n "$1" ] && APPS="${APPS}$1 "
    done < "$APPS_FILE"
  fi
  touch "$LOAD_STAMP"
}

enable_keep() {
  if [ -n "$HOLD_PID" ] && kill -0 "$HOLD_PID" 2>/dev/null; then
    return
  fi
  [ -r "$DEX_FILE" ] || return
  CLASSPATH="$DEX_FILE" /system/bin/app_process /system/bin \
    --nice-name=keepawake_hold WakeHold "$LOCK_FLAGS" "$LOCK_TAG" \
    </dev/null >/dev/null 2>&1 &
  HOLD_PID=$!
}

disable_keep() {
  if [ -n "$HOLD_PID" ]; then
    kill "$HOLD_PID" 2>/dev/null
    wait "$HOLD_PID" 2>/dev/null
    HOLD_PID=""
  fi
}

is_keyguard_showing() {
  dumpsys window 2>/dev/null | grep -qE "mShowingLockscreen=true|isStatusBarKeyguard=true"
}

start_logcat() {
  (
    trap 'kill "$lpid" 2>/dev/null; exit 0' TERM INT HUP
    logcat -b events -T 1 -v tag -s wm_set_resumed_activity:I power_screen_state:I >&3 2>/dev/null &
    lpid=$!
    wait "$lpid" 2>/dev/null
    printf 'EV_LOGCAT_EXIT\n' >&3
  ) &
  LOGCAT_PID=$!
}

cleanup() {
  disable_keep
  [ -n "$LOGCAT_PID" ] && kill "$LOGCAT_PID" 2>/dev/null
  exec 3>&- 2>/dev/null
  rm -f "$FIFO" "$PID_FILE"
  exit 0
}
trap cleanup INT TERM HUP

load_config

rm -f "$FIFO"
mkfifo "$FIFO"
exec 3<>"$FIFO"

start_logcat

while IFS= read -r line <&3; do
  case "$line" in
    *wm_set_resumed_activity*\[*)
      if [ "$APPS_FILE" -nt "$LOAD_STAMP" ] || [ "$CONF_FILE" -nt "$LOAD_STAMP" ]; then
        load_config
      fi
      _rest=${line#*\[}
      _rest=${_rest#*,}
      _comp=${_rest%%,*}
      _pkg=${_comp%%/*}
      case "$APPS" in
        *" $_pkg "*)
          in_whitelist=1
          enable_keep
          ;;
        *)
          in_whitelist=0
          disable_keep
          ;;
      esac
      ;;
    *power_screen_state*\[*)
      _rest=${line#*\[}
      _state=${_rest%%,*}
      if [ "$_state" = "0" ]; then
        disable_keep
      elif [ "$_state" = "1" ] && [ "$in_whitelist" -eq 1 ]; then
        # 兼容无锁屏直进游戏；有锁屏时等待解锁后的 wm_set_resumed_activity 触发
        is_keyguard_showing || enable_keep
      fi
      ;;
    "EV_LOGCAT_EXIT")
      sleep 2
      start_logcat
      ;;
  esac
done

cleanup
