#!/usr/bin/env bash

# Terminate already running bar instances for this user and wait cleanly (max ~5s)
killall -u "$USER" -q polybar || true
wait_steps=0
while pgrep -u "$UID" -x polybar >/dev/null; do
  wait_steps=$((wait_steps + 1))
  if [ "$wait_steps" -ge 50 ]; then
    pkill -9 -u "$UID" -x polybar 2>/dev/null || true
    break
  fi
  sleep 0.1
done

# Launch bar preserving startup stderr (single overwritten log, no unbounded growth)
err_log="${XDG_RUNTIME_DIR:-/tmp}/polybar-${USER}.err"
polybar -q top >/dev/null 2>"$err_log" &
disown
