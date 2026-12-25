#!/bin/sh

# Detecta dinámicamente interfaces VPN activas (tun* y wg*)
VPN_IFACE=""
VPN_IP=""

for net_path in /sys/class/net/tun* /sys/class/net/wg*; do
  [ -d "$net_path" ] || continue
  iface=${net_path##*/}
  ip_addr=$(ip -4 -br addr show "$iface" 2>/dev/null | awk '{print $3}' | cut -d/ -f1)
  VPN_IFACE="$iface"
  if [ -n "$ip_addr" ]; then
    VPN_IP="$ip_addr"
    break
  fi
done

if [ -n "$VPN_IP" ]; then
  echo "%{F#1bbf3e}%{T2}󰅣  %{T-}%{F#ffffff}$VPN_IP"
elif [ -n "$VPN_IFACE" ]; then
  echo "%{F#1bbf3e}%{T2}󰅤  %{T-}%{F#ffffff}Error"
else
  echo "%{F#1bbf3e}%{T2}󰅤  %{T-}%{F#ffffff}Disconnected"
fi
