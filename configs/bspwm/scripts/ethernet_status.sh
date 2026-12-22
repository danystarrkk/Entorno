#!/bin/sh

# Extrae la IP de salida en una sola invocación (2 procesos en vez de 5)
IP=$(ip -4 route get 8.8.8.8 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}')

if [ -n "$IP" ]; then
  # Aplicamos %{T2} para el ícono y dejamos un espacio extra para evitar el corte
  echo "%{F#2495e7}%{T2}󰈀  %{T-}%{F#ffffff}$IP"
else
  # Mismo truco para cuando estés desconectado
  echo "%{F#2495e7}%{T2}󰈂  %{T-}%{F#ffffff}Disconnected"
fi
