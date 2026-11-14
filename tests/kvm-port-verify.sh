#!/usr/bin/env bash
# Regression checks for the KVM-QEMU port (Spec: odd/tasks/kvm-qemu-overhaul.md, S1-S4).
# Structural contracts + picom sed round-trip. Exits 1 on the first failure.
# Note: the installer itself needs a live Kali + sudo + network and is not executed here.

set -u

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

fail() { echo "FAIL: $1" >&2; exit 1; }
ok() { echo "ok: $1"; }

# ---------- S1: installer correctness ----------
bash -n postInstall.sh || fail "bash -n postInstall.sh"
bash -n configs/polybar/launch.sh || fail "bash -n configs/polybar/launch.sh"
for bin in configs/rofi/bin/*; do
  bash -n "$bin" || fail "bash -n $bin"
done

if command -v zsh >/dev/null 2>&1; then
  for z in configs/files/.zshrc configs/files/.p10k.zsh configs/files_root/.zshrc configs/files_root/.p10k.zsh; do
    zsh -n "$z" || fail "zsh -n $z"
  done
fi

grep -q fonts-ubuntu postInstall.sh && fail "fonts-ubuntu presente (no existe en kali-rolling)"
grep -qE '(^| )wmname( |$)' <(grep -E 'sudo apt install' postInstall.sh) && fail "wmname como paquete apt (usar suckless-tools)"
grep -q 'suckless-tools' postInstall.sh || fail "suckless-tools ausente"
grep -q gitconfig postInstall.sh && fail "referencia muerta a .gitconfig"
grep -q 'git wget unzip' postInstall.sh || fail "git/wget/unzip ausentes de la transacción apt"
ok "S1 installer correctness"

# ---------- S2: KVM-QEMU guest stack ----------
grep -q 'qemu-guest-agent spice-vdagent' postInstall.sh || fail "guest stack ausente de la transacción apt"
grep -q 'enable qemu-guest-agent.service' postInstall.sh || fail "systemctl enable qemu-guest-agent ausente"
grep -q 'enable spice-vdagentd.service' postInstall.sh || fail "systemctl enable spice-vdagentd ausente"
grep -q 'killall -q spice-vdagent' configs/bspwm/bspwmrc || fail "bloque SPICE ausente en bspwmrc"
if grep -rIniE 'vmware|open-vm|vmtools|svga|vmwgfx|vmblock' postInstall.sh configs/ README.md >/dev/null; then
  fail "referencias VMware presentes"
fi
ok "S2 kvm guest stack"

# ---------- S3: faithful port of main minus VMware ----------
[ ! -d configs/nvim ] || fail "configs/nvim debería estar eliminado (port de main 39ec701)"
grep -q '^export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin$' configs/files_root/.zshrc || fail "PATH de root sin limpiar"
ok "S3 port fidelity"

# ---------- S4: picom backend auto-detection ----------
[ "$(grep -cE '^backend[[:space:]]*=' configs/picom/picom.conf)" = 1 ] || fail "ancla backend != 1 ocurrencia"
[ "$(grep -cE '^blur-background[[:space:]]*=' configs/picom/picom.conf)" = 1 ] || fail "ancla blur-background != 1 ocurrencia"
[ "$(grep -cE '^blur-method[[:space:]]*=' configs/picom/picom.conf)" = 1 ] || fail "ancla blur-method != 1 ocurrencia"
grep -q 'function configurarPicom' postInstall.sh || fail "configurarPicom ausente"
grep -A1 'cp -r "$rutaT/picom"' postInstall.sh | grep -q configurarPicom || fail "configurarPicom no corre tras copiar picom"
grep -q 'local backend="xrender" blur="false"' postInstall.sh || fail "fallback xrender ausente"
grep -q 'llvmpipe|softpipe' postInstall.sh || fail "filtro de renderizado por software ausente"

s="$(mktemp -d)"
trap 'rm -rf "$s"' EXIT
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

# ---------- extras: VM tuning + encoding ----------
grep -qE 'background_opacity[[:space:]]+0.95' configs/kitty/kitty.conf || fail "kitty background_opacity 0.95 ausente"
grep -qE 'window_padding_width[[:space:]]+5' configs/kitty/color.ini || fail "kitty window_padding_width 5 ausente"
grep -q 'enable-ipc = true' configs/polybar/config.ini || fail "polybar enable-ipc ausente"
if grep -rlI $'\xef\xbf\xbd' postInstall.sh README.md configs/ >/dev/null 2>&1; then
  fail "caracteres U+FFFD en archivos de texto"
fi
ok "extras"

echo "ALL CHECKS PASSED"
