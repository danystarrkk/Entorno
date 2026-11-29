#!/usr/bin/env bash

# Terminate already running bar instances
killall -q polybar

# Estado por usuario: /tmp es predecible y compartido (symlink-planting) y el log
# crecía sin límite entre reinicios de bspwm. Se trunca en cada arranque.
log_file="${XDG_STATE_HOME:-$HOME/.local/state}/polybar/polybar.log"
mkdir -p "$(dirname "$log_file")"
: >"$log_file"

# Launch bar
polybar top -r >>"$log_file" 2>&1 & disown

echo "Bars launched..."
