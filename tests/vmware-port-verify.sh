#!/usr/bin/env bash
# Regression checks for the VMware guest port (Spec: odd/tasks/vmware-guest-port.md, S1-S7).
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

# ---------- S2: guest stack VMware (open-vm-tools), sin restos de otros hipervisores ----------
grep -q 'open-vm-tools xf86-input-libinput' postInstall.sh || fail "guest stack ausente de la transacción pacman"
grep -qE 'systemctl enable --now vmtoolsd\.service' postInstall.sh || fail "systemctl enable vmtoolsd ausente"
grep -qE 'systemctl enable --now vmware-vmblock-fuse\.service' postInstall.sh || fail "systemctl enable vmware-vmblock-fuse ausente"
grep -q '/etc/xdg/autostart/vmware-user.desktop' postInstall.sh || fail "autostart vmware-user.desktop ausente"
grep -q '/etc/vmware-tools/vmware-user.desktop' postInstall.sh || fail "origen del autostart ausente"
grep -q 'timesync enable' postInstall.sh || fail "vmware-toolbox-cmd timesync ausente"
grep -q 'vmware-user' configs/bspwm/bspwmrc || fail "bloque vmware-user ausente en bspwmrc"
if grep -rIniE 'kvm|qemu|spice|vdagent|virgl|virtio' postInstall.sh configs/ README.md >/dev/null 2>&1; then
  fail "restos de otros hipervisores presentes"
fi
ok "S2 vmware guest stack"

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
picom_case vmware3d 'echo "direct rendering: Yes"; echo "OpenGL renderer string: SVGA3D"' glx true
picom_case llvmpipe 'echo "direct rendering: Yes"; echo "OpenGL renderer string: llvmpipe (LLVM)"' xrender false
picom_case softpipe 'echo "direct rendering: Yes"; echo "OpenGL renderer string: softpipe"' xrender false
picom_case nodirect 'echo "direct rendering: no"' xrender false
picom_case noglxinfo none xrender false

cp "$fx/real3d/.config/picom/picom.conf" "$fx/before.conf"
env -i HOME="$fx/real3d" PATH="$fx/real3d/bin:/usr/bin:/bin" rutaP="$fx/real3d" bash -c 'source "$1/fn.sh"; configurarPicom' _ "$fx" >/dev/null 2>&1
cmp -s "$fx/before.conf" "$fx/real3d/.config/picom/picom.conf" || fail "configurarPicom no es idempotente"
ok "S4b matriz funcional de configurarPicom"

# ---------- extras: VM tuning + encoding ----------
grep -qE 'background_opacity[[:space:]]+0.85' configs/kitty/kitty.conf || fail "kitty background_opacity 0.85 ausente"
grep -qE 'window_padding_width[[:space:]]+5' configs/kitty/color.ini || fail "kitty window_padding_width 5 ausente"
grep -q 'enable-ipc = true' configs/polybar/config.ini || fail "polybar enable-ipc ausente"
if grep -rlI $'\xef\xbf\xbd' postInstall.sh README.md configs/ >/dev/null 2>&1; then
  fail "caracteres U+FFFD en archivos de texto"
fi
ok "extras"

# ---------- S5: una sola paleta (ayu dark) en todo configs/ ----------
# Cualquier literal de color fuera de la paleta ayu dark es una regresión.
AYU_PALETTE="0d1017 10141c 161a24 1b1f29 3388ff 39bae6 5a6673 686868 70bf56 93e2c8 \
95e6cb 4fbfff 59c2ff f06b73 f07178 ff8f40 fdb04c ffb454 aad94c d0a1ff \
d2a6ff e6b450 e6c08a f29668 d95757 c7c7c7 fcf8ec ffffff"
foreign=""
while IFS= read -r hex; do
  hex="${hex#\#}"
  case " $AYU_PALETTE " in
    *" ${hex,,} "*) ;;
    *) foreign="${foreign}${hex} " ;;
  esac
done < <(grep -rhoIE '#[0-9a-fA-F]{6}' configs/ \
  --include='*.ini' --include='*.conf' --include='*.rasi' --include='*.zsh' \
  --include='*.zshrc' --include='*.sh' --include='bspwmrc' 2>/dev/null | sort -u)
[ -z "$foreign" ] || fail "colores fuera de la paleta ayu dark: $foreign"
ok "S5 paleta ayu dark unificada"

# ---------- S3 (hardening): lote yay paquete-paquete + gate SDDM ----------
grep -q 'if yay -S --noconfirm dconf' postInstall.sh && fail "S3: el lote grande de yay sigue todo-o-nada"
grep -q 'for pkg in dconf' postInstall.sh || fail "S3: falta el bucle paquete-paquete del lote grande"
grep -qE -- '--noconfirm --needed "\$pkg"' postInstall.sh || fail 'S3: el bucle no usa --noconfirm --needed "$pkg"'
grep -q 'command -v bspwm' postInstall.sh || fail "S3: SDDM sin gate command -v bspwm"
grep -q 'no hay sesión gráfica' postInstall.sh || fail "S3: falta el aviso de sesión gráfica ausente"
bspwm_gate="$(grep -n 'command -v bspwm' postInstall.sh | head -1 | cut -d: -f1)"
sddm_line="$(grep -n 'enable sddm.service' postInstall.sh | head -1 | cut -d: -f1)"
desktop_line="$(grep -n '/usr/share/xsessions/bspwm.desktop' postInstall.sh | head -1 | cut -d: -f1)"
if [ -z "$bspwm_gate" ] || [ -z "$sddm_line" ] || [ -z "$desktop_line" ]; then
  fail "S3: líneas gate/sddm/desktop no encontradas"
fi
[ "$bspwm_gate" -lt "$sddm_line" ] || fail "S3: gate de bspwm no precede a enable sddm"
[ "$bspwm_gate" -lt "$desktop_line" ] || fail "S3: bspwm.desktop queda fuera del gate"
ok "S3 lote paquete-paquete + gate SDDM"

# ---------- S4 (hardening): pasos de red protegidos ----------
grep -qE 'git clone https://aur\.archlinux\.org/yay\.git.*\|\| echo' postInstall.sh || fail "S4: clonación de yay sin proteger"
grep -qE 'makepkg -si.*\|\| echo' postInstall.sh || fail "S4: makepkg -si sin proteger"
grep -qE 'xdg-user-dirs-update --force.*\|\| echo' postInstall.sh || fail "S4: xdg-user-dirs-update sin proteger"
grep -qE 'wget.*Hack\.zip.*\|\| echo' postInstall.sh || fail "S4: wget Hack.zip sin proteger"
grep -qE 'unzip -o.*Hack\.zip.*\|\| echo' postInstall.sh || fail "S4: unzip Hack.zip sin proteger"
grep -qE 'wget.*JetBrainsMono\.zip.*\|\| echo' postInstall.sh || fail "S4: wget JetBrainsMono.zip sin proteger"
grep -qE 'unzip -o.*JetBrainsMono\.zip.*\|\| echo' postInstall.sh || fail "S4: unzip JetBrainsMono.zip sin proteger"
grep -qE 'danystarrkk/nvim.*\|\| echo' postInstall.sh || fail "S4: clonación de nvim sin proteger"
grep -qE 'sudo wget -O /usr/share/zsh-sudo.*\|\| echo' postInstall.sh || fail "S4: wget del plugin sudo sin proteger"
grep -qE 'junegunn/fzf\.git ~/.fzf.*\|\| echo' postInstall.sh || fail "S4: clonación de fzf (usuario) sin proteger"
grep -qE '~/\.fzf/install --all.*\|\| echo' postInstall.sh || fail "S4: ~/.fzf/install sin proteger"
grep -qE 'junegunn/fzf\.git /root/\.fzf.*\|\| echo' postInstall.sh || fail "S4: clonación de fzf (root) sin proteger"
grep -qE '/root/\.fzf/install --all.*\|\| echo' postInstall.sh || fail "S4: /root/.fzf/install sin proteger"
grep -qE 'powerlevel10k\.git ~/powerlevel10k.*\|\| echo' postInstall.sh || fail "S4: clonación p10k (usuario) sin proteger"
grep -qE 'powerlevel10k\.git /root/powerlevel10k.*\|\| echo' postInstall.sh || fail "S4: clonación p10k (root) sin proteger"
ok "S4 pasos de red protegidos"

# ---------- S5 (hardening): servicios open-vm-tools (vmtoolsd + vmblock + autostart) ----------
grep -q 'enable --now vmtoolsd.service' postInstall.sh || fail "S5: enable vmtoolsd ausente"
grep -q 'enable --now vmware-vmblock-fuse.service' postInstall.sh || fail "S5: enable vmware-vmblock-fuse ausente"
grep -q 'etc/xdg/autostart/vmware-user.desktop' postInstall.sh || fail "S5: path del autostart ausente"
grep -q 'etc/vmware-tools/vmware-user.desktop' postInstall.sh || fail "S5: origen del autostart ausente"
grep -q 'timesync enable' postInstall.sh || fail "S5: timesync de VMware ausente"
ok "S5 servicios open-vm-tools"

# ---------- S9: grupo docker ----------
grep -q 'usermod -aG docker' postInstall.sh || fail "S9: usermod -aG docker ausente"
grep -qE 'id -nG.*docker' postInstall.sh || fail "S9: guard de re-ejecución del grupo docker ausente"
ok "S9 grupo docker"

# ---------- S8: PipeWire en pacman + powermenu sin mpc/amixer ----------
grep -E '^    sudo pacman -S --noconfirm --needed nautilus' postInstall.sh | grep -q 'pipewire pipewire-pulse wireplumber' || fail "S8: stack PipeWire ausente de la transacción pacman"
grep -qE '\bmpc\b|\bamixer\b' configs/rofi/bin/powermenu && fail "S8: powermenu aún referencia mpc/amixer"
ok "S8 PipeWire + powermenu"

# ---------- S11: kvantum + plugin Qt GTK3 en el bucle yay (no en pacman) ----------
grep -qE 'for pkgAur in .*kvantum' postInstall.sh || fail "S11: kvantum fuera del bucle yay"
grep -qE 'for pkgAur in .*qt5gtk3-git' postInstall.sh || fail "S11: plugin Qt GTK3 fuera del bucle yay"
grep -q 'confirmar en la VM' postInstall.sh || fail "S11: comentario de verificación en la VM ausente"
if grep -E '^    sudo pacman -S --noconfirm --needed nautilus' postInstall.sh | grep -qE 'kvantum|qt5gtk'; then
  fail "S11: paquetes Qt sin verificar dentro de la transacción pacman"
fi
ok "S11 kvantum + plugin Qt"

# ---------- S6: dunst en bspwmrc ----------
grep -qE 'pgrep -x dunst >/dev/null \|\| dunst &' configs/bspwm/bspwmrc || fail "S6: autostart de dunst ausente en bspwmrc"
ok "S6 dunst en bspwmrc"

# ---------- S7: picom TTY/DISPLAY ----------
picom_fn="$(sed -n '/^function configurarPicom/,/^}/p' postInstall.sh)"
printf '%s\n' "$picom_fn" | grep -q 'command -v glxinfo' || fail "S7: guard glxinfo ausente en configurarPicom"
printf '%s\n' "$picom_fn" | grep -q 'DISPLAY' || fail "S7: caso TTY/DISPLAY no documentado en configurarPicom"
printf '%s\n' "$picom_fn" | grep -q 'sin DISPLAY' || fail "S7: falta aviso de fallback xrender sin DISPLAY"
ok "S7 picom TTY/DISPLAY"

# ---------- S10: polybar 3.7 ----------
grep -q 'tray-position' configs/polybar/config.ini && fail "S10: tray-position sin migrar"
grep -q 'tray-padding =5' configs/polybar/config.ini && fail "S10: tray-padding del bar sin migrar"
grep -q '^\[module/tray\]$' configs/polybar/config.ini || fail "S10: sección [module/tray] ausente"
grep -q '^type = internal/tray$' configs/polybar/config.ini || fail "S10: type = internal/tray ausente"
grep -qE '^modules-right = .* tray$' configs/polybar/config.ini || fail "S10: módulo tray no agregado a modules-right"
grep -qE '^content(-[a-z]+)?[[:space:]]*=' configs/polybar/modules.ini && fail "S10: claves content* sin migrar a label en modules.ini"
grep -q '^label-foreground = #1b1f29$' configs/polybar/modules.ini || fail "S10: label-foreground (round-*) ausente"
grep -q '^label-background = #1b1f29$' configs/polybar/modules.ini || fail "S10: label-background (space2) ausente"
grep -q '^format-padding = 0$' configs/polybar/modules.ini || fail "S10: format-padding (filesystem) ausente"
ok "S10 polybar 3.7"

# ---------- T3: documentación (README real) ----------
grep -q 'open-vm-tools' README.md || fail "README: open-vm-tools no documentado"
grep -q 'vmtoolsd' README.md || fail "README: vmtoolsd no documentado"
grep -q 'vmware-user.desktop' README.md || fail "README: autostart vmware-user no documentado"
grep -q 'vmwgfx' README.md || fail "README: módulo vmwgfx no documentado"
grep -q 'pipewire' README.md || fail "README: PipeWire no documentado"
grep -q 'usermod -aG docker' README.md || fail "README: grupo docker no documentado"
grep -q 'kvantum' README.md || fail "README: kvantum/Qt no documentado"
grep -q 'Burpsuite-Professional' README.md || fail "README: dependencia Burp Pro no documentada"
grep -q 'super + {d,r,p,s}' configs/rofi/README.md || fail "rofi README: atajos {d,r,p,s} ausentes"
grep -q 'powermenu' configs/rofi/README.md || fail "rofi README: powermenu sin documentar"
ok "T3 documentación"

# ---------- T8: red con GUI (NetworkManager + nm-applet) ----------
grep -E '^    sudo pacman -S --noconfirm --needed nautilus' postInstall.sh | grep -q 'networkmanager network-manager-applet' || fail "T8 red: networkmanager/nm-applet ausente de la transacción pacman"
grep -q 'systemctl enable --now NetworkManager.service' postInstall.sh || fail "T8 red: enable de NetworkManager ausente"
grep -q 'gestor de red activo' postInstall.sh || fail "T8 red: guard de otro gestor activo ausente"
grep -qE 'pgrep -x nm-applet >/dev/null \|\| nm-applet &' configs/bspwm/bspwmrc || fail "T8 red: autostart de nm-applet ausente en bspwmrc"
grep -q 'NetworkManager' README.md || fail "T8 red: NetworkManager no documentado en README"
ok "T8 red: NetworkManager + nm-applet"

# ---------- T9: contraste de pestañas kitty (activo mucho más claro) ----------
grep -q '^active_tab_background #3388ff$' configs/kitty/kitty.conf || fail "T9: active_tab_background != #3388ff"
grep -q '^active_tab_foreground #0d1017$' configs/kitty/kitty.conf || fail "T9: active_tab_foreground != #0d1017"
grep -q '^inactive_tab_background #161a24$' configs/kitty/kitty.conf || fail "T9: inactive_tab_background != #161a24"
grep -q '^inactive_tab_foreground #c7c7c7$' configs/kitty/kitty.conf || fail "T9: inactive_tab_foreground != #c7c7c7"
grep -qE '^no-fading-openclose = true;$' configs/picom/picom.conf || fail "T9: no-fading-openclose != true"
ok "T9 contraste de pestañas + picom sin fade de apertura"

# ---------- T10: GUI de red networkmanager-dmenu (rofi) ----------
grep -E '^    sudo pacman -S --noconfirm --needed nautilus' postInstall.sh | grep -q 'networkmanager-dmenu' || fail "T10: networkmanager-dmenu ausente de la transacción pacman"
grep -qFx 'super + w' configs/sxhkd/sxhkdrc || fail "T10: atajo super+w ausente en sxhkdrc"
grep -q 'networkmanager_dmenu' configs/sxhkd/sxhkdrc || fail "T10: sxhkdrc no lanza networkmanager_dmenu"
grep -q '^dmenu_command = rofi -dmenu$' configs/networkmanager-dmenu/config.ini || fail "T10: config sin rofi -dmenu"
grep -q 'cp -r \$rutaT/networkmanager-dmenu' postInstall.sh || fail "T10: copia del config ausente"
grep -q 'networkmanager-dmenu' README.md || fail "T10: networkmanager-dmenu no documentado en README"
ok "T10 red: networkmanager-dmenu + atajo super+w"

echo "ALL CHECKS PASSED"
