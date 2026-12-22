#!/usr/bin/env bash

# Terminate already running bar instances and wait cleanly
killall -q polybar
while pgrep -u "$UID" -x polybar >/dev/null; do
  sleep 0.1
done

# Launch bar (quiet, sin watcher -r ni log ilimitado en /tmp)
polybar -q top >/dev/null 2>&1 &
disown

