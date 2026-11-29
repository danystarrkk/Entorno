#!/bin/sh

TARGET_FILE="$HOME/.config/bin/target"

# Verificamos si el archivo existe y leemos su contenido de un solo golpe
if [ -f "$TARGET_FILE" ]; then
  read -r ip_target name_target <"$TARGET_FILE"

  if [ -n "$ip_target" ] && [ -n "$name_target" ]; then
    # Ícono grande con espacio para que no se corte
    echo "%{F#f07178}%{T2}󰯐 %{T-}%{F#fcf8ec}$ip_target - $name_target"
  elif [ -n "$ip_target" ]; then
    echo "%{F#f07178}%{T2}󰯐 %{T-}%{F#fcf8ec}$ip_target"
  else
    # Ícono grande de "No target" con espacio
    echo "%{F#f07178}%{T2}󰓾 %{T-}%{F#fcf8ec}No target"
  fi
else
  echo "%{F#f07178}%{T2}󰓾 %{T-}%{F#fcf8ec}No target"
fi
