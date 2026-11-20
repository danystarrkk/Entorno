#!/usr/bin/env bash
# Regression checks for the KVM-QEMU port on the `arch` branch (Spec: odd/tasks/arch-kvm-qemu.md, S1-S3).
# Structural contracts + picom sed round-trip. Exits 1 on the first failure.
# Note: the installer itself needs a live Arch guest + sudo + network and is not executed here.

set -u

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

fail() { echo "FAIL: $1" >&2; exit 1; }
ok() { echo "ok: $1"; }

# ---------- S1: installer correctness (Arch) ----------
bash -n postInstall.sh || fail "bash -n postInstall.sh"
sh -n configs/bspwm/bspwmrc || fail "sh -n configs/bspwm/bspwmrc"
bash -n configs/polybar/launch.sh || fail "bash -n configs/polybar/launch.sh"
for bin in configs/rofi/bin/*; do
  bash -n "$bin" || fail "bash -n $bin"
done

if command -v zsh >/dev/null 2>&1; then
  for z in configs/files/.zshrc configs/files/.p10k.zsh configs/files_root/.zshrc configs/files_root/.p10k.zsh; do
    zsh -n "$z" || fail "zsh -n $z"
  done
fi

grep -qE '(^|[[:space:]])wmname([[:space:]]|$)' postInstall.sh || fail "wmname ausente (paquete Arch correcto)"
grep -q 'base-devel git' postInstall.sh || fail "git ausente de las transacciones"
grep -q 'wget' postInstall.sh || fail "wget ausente"
grep -q 'unzip' postInstall.sh || fail "unzip ausente"
grep -q 'psmisc' postInstall.sh || fail "psmisc (killall) ausente: bspwmrc y polybar/launch.sh lo usan"
grep -q 'gitconfig' postInstall.sh && fail "referencia muerta a .gitconfig"
ok "S1 installer correctness"

# ---------- S2: KVM-QEMU guest stack, sin VMware ----------
grep -q 'qemu-guest-agent spice-vdagent' postInstall.sh || fail "guest stack ausente de la transacción pacman"
grep -q 'enable qemu-guest-agent.service' postInstall.sh || fail "systemctl enable qemu-guest-agent ausente"
grep -q 'enable spice-vdagentd.service' postInstall.sh || fail "systemctl enable spice-vdagentd ausente"
grep -q 'killall -q spice-vdagent' configs/bspwm/bspwmrc || fail "bloque SPICE ausente en bspwmrc"
if grep -rIniE 'vmware|open-vm|vmtools|svga|vmwgfx|vmblock' postInstall.sh configs/ README.md >/dev/null 2>&1; then
  fail "referencias VMware presentes"
fi
ok "S2 kvm guest stack"

# ---------- S3: port fidelity ----------
grep -q '^export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin$' configs/files_root/.zshrc || fail "PATH de root sin limpiar"
ok "S3 port fidelity"

# ---------- S4: picom backend auto-detection ----------
[ "$(grep -cE '^backend[[:space:]]*=' configs/picom/picom.conf)" = 1 ] || fail "ancla backend != 1 ocurrencia"
[ "$(grep -cE '^blur-background[[:space:]]*=' configs/picom/picom.conf)" = 1 ] || fail "ancla blur-background != 1 ocurrencia"
[ "$(grep -cE '^blur-method[[:space:]]*=' configs/picom/picom.conf)" = 1 ] || fail "ancla blur-method != 1 ocurrencia"
grep -q 'function configurarPicom' postInstall.sh || fail "configurarPicom ausente"
grep -A1 'rutaT/picom' postInstall.sh | grep -q configurarPicom || fail "configurarPicom no corre tras copiar picom"
grep -q 'local backend="xrender" blur="false"' postInstall.sh || fail "fallback xrender ausente"
grep -q 'llvmpipe|softpipe' postInstall.sh || fail "filtro de renderizado por software ausente"

s="$(mktemp -d)"
fx="$(mktemp -d)"
trap 'rm -rf "$s" "$fx"' EXIT
apply_sed() {
  # Exact same expressions as configurarPicom() in postInstall.sh
  sed -E -i \
    -e "s/^(backend[[:space:]]*=[[:space:]]*)\"?[a-z_]+\"?;?/\1\"$1\";/" \
    -e "s/^(blur-background[[:space:]]*=[[:space:]]*)\"?[a-z]+\"?;?/\1$2;/" \
    "$3"
}

cp configs/picom/picom.conf "$s/t.conf"
apply_sed xrender false "$s/t.conf"
grep -qE '^backend = "xrender";$' "$s/t.conf" || fail "sed xrender: backend no conmutó"
grep -qE '^blur-background = false;$' "$s/t.conf" || fail "sed xrender: blur-background no conmutó"
grep -qE '^blur-method = "dual_kawase";$' "$s/t.conf" || fail "sed: blur-method alterado"
grep -qE '^blur-background-frame = false;$' "$s/t.conf" || fail "sed: blur-background-frame alterado"
grep -qE '^blur-background-fixed = false;$' "$s/t.conf" || fail "sed: blur-background-fixed alterado"
apply_sed xrender false "$s/t.conf"
grep -qE '^backend = "xrender";$' "$s/t.conf" || fail "sed: no idempotente"
apply_sed glx true "$s/t.conf"
grep -qE '^backend = "glx";$' "$s/t.conf" || fail "sed glx: backend no restauró"
grep -qE '^blur-background = true;$' "$s/t.conf" || fail "sed glx: blur-background no restauró"
ok "S4 picom auto-detect contract"

# ---------- S4b: functional matrix driving the real configurarPicom() ----------
sed -n '/^function configurarPicom/,/^}/p' postInstall.sh >"$fx/fn.sh"
grep -q 'function configurarPicom' "$fx/fn.sh" || fail "extracción de configurarPicom falló"

picom_case() { # $1 etiqueta, $2 fake glxinfo ('none' = sin glxinfo), $3 backend esperado, $4 blur esperado
  local d="$fx/$1" out
  mkdir -p "$d/.config/picom" "$d/bin"
  cp configs/picom/picom.conf "$d/.config/picom/picom.conf"
  if [ "$2" != "none" ]; then
    printf '#!/bin/sh\n%s\n' "$2" >"$d/bin/glxinfo"
    chmod +x "$d/bin/glxinfo"
  fi
  out="$(env -i HOME="$d" PATH="$d/bin:/usr/bin:/bin" rutaP="$d" bash -c 'source "$1/fn.sh"; configurarPicom' _ "$fx" 2>&1)" || fail "$1: configurarPicom falló: $out"
  grep -qE "^backend = \"$3\";$" "$d/.config/picom/picom.conf" || fail "$1: backend != $3"
  grep -qE "^blur-background = $4;$" "$d/.config/picom/picom.conf" || fail "$1: blur-background != $4"
  grep -qE '^blur-method = "dual_kawase";$' "$d/.config/picom/picom.conf" || fail "$1: blur-method alterado"
}

picom_case real3d 'echo "direct rendering: Yes"; echo "OpenGL renderer string: virtio_gl"' glx true
picom_case llvmpipe 'echo "direct rendering: Yes"; echo "OpenGL renderer string: llvmpipe (LLVM)"' xrender false
picom_case softpipe 'echo "direct rendering: Yes"; echo "OpenGL renderer string: softpipe"' xrender false
picom_case nodirect 'echo "direct rendering: no"' xrender false
picom_case noglxinfo none xrender false

cp "$fx/real3d/.config/picom/picom.conf" "$fx/before.conf"
env -i HOME="$fx/real3d" PATH="$fx/real3d/bin:/usr/bin:/bin" rutaP="$fx/real3d" bash -c 'source "$1/fn.sh"; configurarPicom' _ "$fx" >/dev/null 2>&1
cmp -s "$fx/before.conf" "$fx/real3d/.config/picom/picom.conf" || fail "configurarPicom no es idempotente"
ok "S4b matriz funcional de configurarPicom"

# ---------- extras: VM tuning + encoding ----------
grep -qE 'background_opacity[[:space:]]+0.95' configs/kitty/kitty.conf || fail "kitty background_opacity 0.95 ausente"
grep -qE 'window_padding_width[[:space:]]+5' configs/kitty/color.ini || fail "kitty window_padding_width 5 ausente"
grep -q 'enable-ipc = true' configs/polybar/config.ini || fail "polybar enable-ipc ausente"
if grep -rlI $'\xef\xbf\xbd' postInstall.sh README.md configs/ >/dev/null 2>&1; then
  fail "caracteres U+FFFD en archivos de texto"
fi
ok "extras"

echo "ALL CHECKS PASSED"
