#!/bin/sh

# Extrae la IP de salida en una sola invocación; fallback para redes de laboratorio sin default gateway
IP=$(ip -4 route get 8.8.8.8 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}')

if [ -z "$IP" ]; then
  IP=$(ip -4 -br addr show scope global up 2>/dev/null |
    awk '$1 !~ /^(lo|docker|br-|veth|tun|wg|virbr)/ && $3 != "" {split($3, a, "/"); print a[1]; exit}')
fi

if [ -n "$IP" ]; then
  echo "%{F#2495e7}%{T2}󰈀  %{T-}%{F#ffffff}$IP"
else
  echo "%{F#2495e7}%{T2}󰈂  %{T-}%{F#ffffff}Disconnected"
fi
