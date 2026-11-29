#!/usr/bin/bash

set -Eeuo pipefail

############# Colores ##############

greenColour="\e[0;32m\033[1m"
endColour="\033[0m\e[0m"
redColour="\e[0;31m\033[1m"
blueColour="\e[0;34m\033[1m"
yellowColour="\e[0;33m\033[1m"
purpleColour="\e[0;35m\033[1m"
turquoiseColour="\e[0;36m\033[1m"
grayColour="\e[0;37m\033[1m"

###################################

########## Salir ########

function ctrl_c() {
  echo -e ""
  exit 130
}

function errReport() {
  echo -e "\n${redColour}[!] Error en la línea ${1} al ejecutar: ${2}${endColour}"
}

trap ctrl_c SIGINT
trap 'errReport "${LINENO}" "${BASH_COMMAND}"' ERR

#########################

####### Varibles Globales ######

rutaP="$HOME"
rutaE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
rutaT="$rutaE/configs"

################################

############## Funciones Globales #############

function installDependencias() {

  clear

  echo -e "\n\t ${blueColour} Instalación del Entorno \n\n${endColour}"

  echo -en "${turquoiseColour}[1] Instalar dependencias [y/n]: ${endColour}" && read opt1
  opt1="${opt1:-n}"

  if [[ "$opt1" == "y" ]]; then
    echo -e "\n${purpleColour}    [+] Instalando Dependencias......${endColour}"

    sudo pacman -Syu

    sudo pacman -S --needed --noconfirm base-devel git

    # Anti-duplicados (S3): si BlackArch ya está habilitado, no volver a correr strap.sh.
    if grep -qE '^[[:space:]]*\[blackarch\]' /etc/pacman.conf; then
      echo -e "${yellowColour}[!] El repositorio BlackArch ya está habilitado, se omite strap.sh....${endColour}"
    else
      echo -e "${blueColour}[+] Instalando repositorio BlackArch...${endColour}"

      strapDir="$(mktemp -d)"

      if curl -fsSL -o "${strapDir}/strap.sh" https://blackarch.org/strap.sh &&
        curl -fsSL -o "${strapDir}/strap.sh.sha1" https://blackarch.org/strap.sh.sha1 &&
        (cd "${strapDir}" && sha1sum -c strap.sh.sha1); then
        chmod +x "${strapDir}/strap.sh"
        sudo "${strapDir}/strap.sh" || echo -e "${yellowColour}[!] Falló la ejecución de strap.sh, se continúa sin el repositorio BlackArch....${endColour}"
      else
        echo -e "${yellowColour}[!] Falló la descarga o la verificación SHA1 de strap.sh, se continúa sin el repositorio BlackArch....${endColour}"
      fi

      rm -rf "${strapDir}"

      sudo pacman -Syu
    fi

    # Transacción pacman SOLO con paquetes de repos oficiales.
    # Stack gráfico VMware (vmwgfx 3D + GLX de Mesa): mesa = DRI vmwgfx + GLX,
    # mesa-utils = glxinfo (lo usa configurarPicom),
    # xorg-server = servidor + driver modesetting (con glamor).
    # Integración guest VMware: open-vm-tools (vmtoolsd con el host; vmware-user
    # con portapapeles, arrastre y resolución adaptativa) y xf86-input-libinput
    # (entrada moderna; no se instala xf86-input-vmmouse, choca con libinput).
    # psmisc = killall (lo usan bspwmrc y polybar/launch.sh).
    # S1: jdk21-openjdk = JDK21 binario oficial (extra), sin compilar.
    # S8: pipewire/pipewire-pulse/wireplumber = stack de audio del guest (no hay
    # tarjeta de sonido); el powermenu ya no usa mpc/amixer.
    # Red sin consola: networkmanager gestiona el dispositivo interno de la VM y
    # network-manager-applet (nm-applet) da la GUI en la bandeja de polybar.
    sudo pacman -S --noconfirm --needed nautilus nmap arp-scan gobuster openbsd-netcat openssh python wget ttf-dejavu ttf-liberation noto-fonts noto-fonts-cjk noto-fonts-emoji noto-fonts-extra ttf-ubuntu-font-family ttf-opensans ttf-roboto adobe-source-han-sans-otc-fonts adobe-source-han-serif-otc-fonts xdg-user-dirs mesa mesa-utils xorg-server jdk21-openjdk open-vm-tools xf86-input-libinput psmisc pipewire pipewire-pulse wireplumber networkmanager network-manager-applet networkmanager-dmenu

    if grep -qE '^[[:space:]]*\[blackarch\]' /etc/pacman.conf; then
      echo -e "${blueColour}[+] Instalando herramientas de BlackArch...${endColour}"

      sudo pacman -S --noconfirm --needed whatweb ffuf wfuzz burpsuite seclists || echo -e "${yellowColour}[!] Error instalando herramientas de BlackArch, se continúa....${endColour}"

      echo -e "${greenColour}[+] Repositorio BlackArch instalado correctamente${endColour}"
    else
      echo -e "${yellowColour}[!] El repositorio BlackArch no está habilitado en /etc/pacman.conf, se omiten sus herramientas....${endColour}"
    fi

    echo -e "${blueColour}[+] Instalando yay ${endColour}\n"

    # Anti-duplicados (S3): si yay ya está instalado, no clonar ni compilar nada.
    if command -v yay >/dev/null 2>&1; then
      echo -e "${yellowColour}    [!] Ya está instalado yay, se omite la compilación....${endColour}"
    else
      if [ ! -d "${rutaT}/yay" ]; then
        git clone https://aur.archlinux.org/yay.git "${rutaT}/yay" || echo -e "${yellowColour}[!] Falló la clonación de yay, se continúa sin él....${endColour}"
      else
        echo -e "${yellowColour}    [!] Ya existe ${rutaT}/yay, se omite la clonación....${endColour}"
      fi

      if [ -d "${rutaT}/yay" ]; then
        (cd "${rutaT}/yay" && makepkg -si) || echo -e "${yellowColour}[!] Falló la compilación de yay, se continúa sin él....${endColour}"
      fi
      cd "${rutaE}"
    fi

    # SOLO paquetes de repos oficiales verificados (archlinux.org API).
    # Los AUR van en el bucle guardado de abajo: un target inexistente no debe
    # abortar esta transacción completa (misma lección que BlackArch roto).
    # S3: lote paquete-paquete como el bucle AUR: un fallo avisa y se continúa;
    # por eso más abajo SDDM solo se habilita si bspwm quedó instalado.
    for pkg in dconf glib2 papirus-icon-theme net-tools flameshot pocl xclip xsel neovim xorg-xsetroot vim zsh bspwm sxhkd picom polybar rofi feh kitty zsh-syntax-highlighting bat lsd npm wmname dash glib2-devel gtkmm3 firefox docker docker-compose unzip sddm arandr less tree ripgrep maim dunst libnotify xdotool alsa-utils viewnior mpc xorg-xrandr xorg-setxkbmap; do
      if ! yay -S --noconfirm --needed "$pkg"; then
        echo -e "${yellowColour}[!] Falló el paquete ${pkg}, se continúa sin él....${endColour}"
      fi
    done

    echo -e "${greenColour}    [+] Instalación de dependecias completada (revisar los avisos anteriores).....${endColour}"

    # Paquetes AUR uno por uno (S2): si alguno falla o no existe, aviso y continúa.
    # jdk22-graalvm-bin fuera: S1 lo reemplaza por jdk21-openjdk de repo.
    # i3lock-fancy no existe en AUR ni en repo: se usa i3lock-fancy-git (binario i3lock-fancy).
    # S11: kvantum (repo extra) + qt5gtk3-git (plugin Qt5 para QT_QPA_PLATFORMTHEME=gtk3);
    # verificados contra las APIs de Arch (no contra el host); confirmar en la VM que
    # resuelven las apps Qt instaladas. Si alguno falta, el bucle continúa.
    for pkgAur in arc-gtk-theme nitrogen i3lock-fancy-git kvantum qt5gtk3-git; do
      if ! yay -S --noconfirm --needed "$pkgAur"; then
        echo -e "${yellowColour}[!] Falló el paquete AUR ${pkgAur}, se continúa sin él....${endColour}"
      fi
    done

  else
    echo -e "\n\t${redColour}[!] No se instalaran las dependecias, no se recomienda omitir este paso...  ${endColour}"
  fi

}

function configurarPicom() {
  # S4: auto-detección del backend de picom para el guest VMware.
  # 3D real (vmwgfx / SVGA3D con "Accelerate 3D graphics" en la VM) ->
  # glx + blur dual_kawase; sin 3D (llvmpipe) -> xrender (CPU).
  # S7: glxinfo necesita DISPLAY; sin glxinfo no hay nada que detectar, y desde
  # una TTY (sin DISPLAY) glxinfo falla -> la condición es falsa y se conserva el
  # fallback xrender (se avisa más abajo). Correr bajo X para detectar vmwgfx.
  local picomConf="$rutaP/.config/picom/picom.conf"
  [ -f "$picomConf" ] || return 0

  local backend="xrender" blur="false"

  if command -v glxinfo >/dev/null 2>&1 &&
    glxinfo -B 2>/dev/null | grep -qi "direct rendering: yes" &&
    ! glxinfo -B 2>/dev/null | grep -qiE "llvmpipe|softpipe"; then
    backend="glx"
    blur="true"
  fi

  sed -E -i \
    -e "s/^(backend[[:space:]]*=[[:space:]]*)\"?[a-z_]+\"?;?/\1\"${backend}\";/" \
    -e "s/^(blur-background[[:space:]]*=[[:space:]]*)\"?[a-z]+\"?;?/\1${blur};/" \
    "$picomConf"

  if [ "$backend" == "glx" ]; then
    echo -e "${greenColour}    [+] Picom: backend glx + blur dual_kawase (3D detectada)....${endColour}"
  elif [ -z "${DISPLAY:-}" ]; then
    echo -e "${yellowColour}    [!] Picom: sin DISPLAY (TTY), sin detección 3D: se conserva backend xrender sin blur....${endColour}"
  else
    echo -e "${yellowColour}    [!] Picom: backend xrender sin blur (sin 3D acelerada)....${endColour}"
  fi
}

function configuracionEntorno() {

  echo -en "\n${blueColour}[2] Desea configurar el Entorno [y/n]:${endColour}" && read opt1
  opt1="${opt1:-n}"

  if [[ "$opt1" == "y" ]]; then

    echo -e "\n${turquoiseColour}[+] Configuración del Entorno: ${endColour}"

    xdg-user-dirs-update --force || echo -e "${yellowColour}[!] Falló xdg-user-dirs-update (¿rechazó el paso 1?), se continúa....${endColour}"

    # Anti-duplicados (S3): solo descargar/descomprimir si la fuente aún no está.
    if [ -n "$(ls -A "$rutaT/fonts/HackNerdFonts" 2>/dev/null)" ]; then
      echo -e "${yellowColour}    [!] Ya están las fuentes HackNerdFonts, se omite la descarga....${endColour}"
    else
      wget -P $rutaT https://github.com/ryanoasis/nerd-fonts/releases/download/v3.4.0/Hack.zip || echo -e "${yellowColour}[!] Falló la descarga de HackNerdFonts, se continúa....${endColour}"
      mkdir -p $rutaT/fonts/HackNerdFonts
      unzip -o $rutaT/Hack.zip -d $rutaT/fonts/HackNerdFonts || echo -e "${yellowColour}[!] Falló descomprimir HackNerdFonts, se continúa....${endColour}"
      rm -rf $rutaT/Hack.zip
    fi

    if [ -n "$(ls -A "$rutaT/fonts/JetBrainsMono" 2>/dev/null)" ]; then
      echo -e "${yellowColour}    [!] Ya están las fuentes JetBrainsMono, se omite la descarga....${endColour}"
    else
      wget -P $rutaT https://github.com/ryanoasis/nerd-fonts/releases/download/v3.4.0/JetBrainsMono.zip || echo -e "${yellowColour}[!] Falló la descarga de JetBrainsMono, se continúa....${endColour}"
      mkdir -p $rutaT/fonts/JetBrainsMono
      unzip -o $rutaT/JetBrainsMono.zip -d $rutaT/fonts/JetBrainsMono || echo -e "${yellowColour}[!] Falló descomprimir JetBrainsMono, se continúa....${endColour}"
      rm -rf $rutaT/JetBrainsMono.zip
    fi

    mkdir -p $rutaP/.config/bin
    touch $rutaP/.config/bin/target

    cp -r $rutaT/bspwm $rutaP/.config
    cp -r $rutaT/sxhkd $rutaP/.config

    chsh -s /bin/zsh
    sudo chsh -s /bin/zsh

    chmod +x $HOME/.config/bspwm/scripts/*

    # Anti-duplicados (S4): no re-copiar wallpapers si ya están en el destino.
    if [ -d "$rutaP/Pictures/wallpapers" ]; then
      echo -e "${yellowColour}    [!] Ya están los wallpapers en $rutaP/Pictures, se omite la copia....${endColour}"
    else
      cp -r $rutaT/wallpapers $rutaP/Pictures
    fi

    if [ ! -d "$rutaP/.config/nvim" ]; then
      git clone --depth=1 https://github.com/danystarrkk/nvim "$rutaP/.config/nvim" || echo -e "${yellowColour}[!] Falló la clonación de nvim, se continúa sin él....${endColour}"
    else
      echo -e "${yellowColour}    [!] Ya existe $rutaP/.config/nvim, se omite la clonación....${endColour}"
    fi

    cp -r $rutaT/kitty $rutaP/.config
    sudo cp -r $rutaT/kitty /root/.config

    # Anti-duplicados (S3): copiar fuentes al sistema solo si no están.
    if [ -d /usr/share/fonts/HackNerdFonts ]; then
      echo -e "${yellowColour}    [!] Ya están las fuentes en /usr/share/fonts, se omite la copia....${endColour}"
    else
      sudo cp -r $rutaT/fonts/* /usr/share/fonts
      sudo fc-cache -fv
    fi

    cp -r $rutaT/picom $rutaP/.config
    configurarPicom

    sudo mkdir -p /usr/share/zsh-sudo/

    # Anti-duplicados (S3): no re-descargar el plugin si ya existe.
    if [ -f /usr/share/zsh-sudo/sudo.plugin.zsh ]; then
      echo -e "${yellowColour}    [!] Ya existe el plugin sudo de zsh, se omite la descarga....${endColour}"
    else
      sudo wget -O /usr/share/zsh-sudo/sudo.plugin.zsh https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/plugins/sudo/sudo.plugin.zsh &>/dev/null || echo -e "${yellowColour}[!] Falló la descarga del plugin sudo de zsh, se continúa....${endColour}"
    fi
    # S1 VMware: open-vm-tools trae unidades con [Install] (sin drop-in).
    # vmtoolsd = integración con el host (hora, apagado, estado);
    # vmware-vmblock-fuse = arrastre y soltar archivos entre host y guest.
    sudo systemctl enable --now vmtoolsd.service || echo -e "${yellowColour}[!] No se pudo habilitar vmtoolsd.service, se continúa....${endColour}"
    sudo systemctl enable --now vmware-vmblock-fuse.service || echo -e "${yellowColour}[!] No se pudo habilitar vmware-vmblock-fuse.service, se continúa....${endColour}"
    # vmware-user (portapapeles + resolución adaptativa) se lanza desde la sesión
    # X por /etc/xdg/autostart/vmware-user.desktop; si el paquete no lo dejó en
    # su sitio, se copia desde /etc/vmware-tools/ (sin ese archivo no hay autofit
    # ni portapapeles en bspwm).
    if [ ! -f /etc/xdg/autostart/vmware-user.desktop ] && [ -f /etc/vmware-tools/vmware-user.desktop ]; then
      sudo cp /etc/vmware-tools/vmware-user.desktop /etc/xdg/autostart/vmware-user.desktop || echo -e "${yellowColour}[!] No se pudo instalar vmware-user.desktop, se continúa....${endColour}"
    fi
    # Sincronización de hora con el host (requiere vmtoolsd corriendo).
    sudo vmware-toolbox-cmd timesync enable || echo -e "${yellowColour}[!] No se pudo habilitar la sincronización de hora de VMware, se continúa....${endColour}"
    # Red sin consola: habilitar NetworkManager solo si no hay otro gestor activo;
    # junto a dhcpcd/networkd/connman pelearía por las interfaces y podría cortar la red.
    if systemctl is-active --quiet systemd-networkd.service 2>/dev/null \
      || systemctl is-active --quiet dhcpcd.service 2>/dev/null \
      || systemctl is-active --quiet connman.service 2>/dev/null \
      || pgrep -x dhcpcd >/dev/null 2>&1; then
      echo -e "${yellowColour}[!] Ya hay un gestor de red activo; NetworkManager no se habilita para no cortar la red....${endColour}"
    else
      sudo systemctl enable --now NetworkManager.service || echo -e "${yellowColour}[!] No se pudo habilitar NetworkManager.service, se continúa....${endColour}"
    fi
    sudo systemctl enable docker.service || echo -e "${yellowColour}[!] No se pudo habilitar docker.service, se continúa....${endColour}"
    # S9: sin el grupo docker, "docker ps" da permission denied. Guardado para
    # re-ejecuciones: solo agrega si el usuario aún no está en el grupo.
    if ! id -nG "$USER" | grep -qw docker; then
      sudo usermod -aG docker "$USER" || echo -e "${yellowColour}[!] No se pudo agregar $USER al grupo docker, se continúa....${endColour}"
    fi

    cd

    if [ ! -d "$HOME/powerlevel10k" ]; then
      git clone --depth=1 https://github.com/romkatv/powerlevel10k.git ~/powerlevel10k &>/dev/null || echo -e "${yellowColour}[!] Falló la clonación de powerlevel10k (usuario), se continúa sin él....${endColour}"
    else
      echo -e "${yellowColour}    [!] Ya existe ~/powerlevel10k, se omite la clonación....${endColour}"
    fi

    rm -rf $rutaP/.p10k.zsh
    rm -rf $rutaP/.zshrc

    cp $rutaT/files/.zshrc $HOME
    cp $rutaT/files/.p10k.zsh $HOME

    if ! sudo test -d /root/powerlevel10k; then
      sudo git clone --depth=1 https://github.com/romkatv/powerlevel10k.git /root/powerlevel10k &>/dev/null || echo -e "${yellowColour}[!] Falló la clonación de powerlevel10k (root), se continúa sin él....${endColour}"
    else
      echo -e "${yellowColour}    [!] Ya existe /root/powerlevel10k, se omite la clonación....${endColour}"
    fi

    sudo rm -rf /root/.p10k.zsh
    sudo rm -rf /root/.zshrc

    sudo cp $rutaT/files_root/.zshrc /root
    sudo cp $rutaT/files_root/.p10k.zsh /root

    rm -rf ~/.config/polybar/
    cp -r $rutaT/polybar $HOME/.config
    cp -r $rutaT/rofi $rutaP/.config
    cp -r $rutaT/networkmanager-dmenu $rutaP/.config
    chmod +x $rutaP/.config/rofi/bin/*

    # S3: SDDM solo si bspwm quedó instalado. Si el lote de yay falló, habilitar
    # SDDM dejaría una pantalla de login sin sesión gráfica posible.
    if command -v bspwm >/dev/null 2>&1; then
      echo -e "${blueColour}[+] Instalando SDDM mínimo...${endColour}"

      # Habilitar el servicio de SDDM
      sudo systemctl enable sddm.service || echo -e "${yellowColour}[!] No se pudo habilitar sddm.service, se continúa....${endColour}"

      # Crear archivo de sesión para bspwm
      sudo tee /usr/share/xsessions/bspwm.desktop >/dev/null <<'EOF'
[Desktop Entry]
Name=bspwm
Comment=Binary space partitioning window manager
Exec=bspwm
Type=Application
EOF
    else
      echo -e "${yellowColour}[!] bspwm NO está instalado: no hay sesión gráfica; se omite habilitar SDDM y crear bspwm.desktop....${endColour}"
    fi

    # Dark theme and icons
    gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' 2>/dev/null || echo -e "${yellowColour}[!] No se pudo aplicar 'prefer-dark' con gsettings, se continúa....${endColour}"
    gsettings set org.gnome.desktop.interface gtk-theme 'Arc-Dark' 2>/dev/null || echo -e "${yellowColour}[!] No se pudo aplicar 'Arc-Dark' con gsettings, se continúa....${endColour}"
    gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark' 2>/dev/null || echo -e "${yellowColour}[!] No se pudo aplicar 'Papirus-Dark' con gsettings, se continúa....${endColour}"

    mkdir -p ~/.config/gtk-3.0

    tee ~/.config/gtk-3.0/settings.ini >/dev/null <<'EOF'
[Settings]
gtk-application-prefer-dark-theme=1
gtk-theme-name=Arc-Dark
gtk-icon-theme-name=Papirus-Dark
EOF

    cd
    if [ ! -d "$HOME/.fzf" ]; then
      git clone --depth 1 https://github.com/junegunn/fzf.git ~/.fzf || echo -e "${yellowColour}[!] Falló la clonación de fzf (usuario), se continúa sin él....${endColour}"
    else
      echo -e "${yellowColour}    [!] Ya existe ~/.fzf, se omite la clonación....${endColour}"
    fi
    ~/.fzf/install --all || echo -e "${yellowColour}[!] Falló la instalación de fzf (usuario), se continúa....${endColour}"

    if ! sudo test -d /root/.fzf; then
      sudo git clone --depth 1 https://github.com/junegunn/fzf.git /root/.fzf || echo -e "${yellowColour}[!] Falló la clonación de fzf (root), se continúa sin él....${endColour}"
    else
      echo -e "${yellowColour}    [!] Ya existe /root/.fzf, se omite la clonación....${endColour}"
    fi
    sudo /root/.fzf/install --all || echo -e "${yellowColour}[!] Falló la instalación de fzf (root), se continúa....${endColour}"

    echo -e "${blueColour}[+] Aplicando variables globales para Tema Oscuro...${endColour}"

    # 1. Forzar a las aplicaciones Qt a usar el motor de GTK3 y tu tema
    for lineaEnv in "QT_QPA_PLATFORMTHEME=gtk3" "QT_STYLE_OVERRIDE=kvantum" "GTK_THEME=Arc-Dark"; do
      if ! sudo grep -qxF "${lineaEnv}" /etc/environment; then
        echo "${lineaEnv}" | sudo tee -a /etc/environment >/dev/null
      fi
    done

    # 2. Asegurar que las aplicaciones GTK4 (si instalas alguna) también sean oscuras
    mkdir -p ~/.config/gtk-4.0
    tee ~/.config/gtk-4.0/settings.ini >/dev/null <<'EOF'
[Settings]
gtk-application-prefer-dark-theme=1
gtk-theme-name=Arc-Dark
gtk-icon-theme-name=Papirus-Dark
EOF

    # 3. Configurar el tema oscuro para el usuario root (vital cuando abres herramientas con sudo)
    sudo mkdir -p /root/.config/gtk-3.0
    sudo tee /root/.config/gtk-3.0/settings.ini >/dev/null <<'EOF'
[Settings]
gtk-application-prefer-dark-theme=1
gtk-theme-name=Arc-Dark
gtk-icon-theme-name=Papirus-Dark
EOF

    # Con set -e, llegar hasta aquí significa que no hubo errores fatales
    echo -e "\n${greenColour}[+] Se completo la configuración del Entorno.... ${endColour}"
  else
    echo -e "${redColour}\n\t[!] Configuración del Entorno Cancelado...\n\n${endColour}"
  fi

}

##### Orden de Ejecución #########

echo -e "${blueColour}[*] Introduce tu contraseña de sudo (solo te la pediremos esta vez):${endColour}"
sudo -v

# Bucle en segundo plano que mantiene sudo activo mientras el script esté corriendo
while true; do
  sudo -n true
  sleep 60
  kill -0 "$$" || exit
done 2>/dev/null &

installDependencias
configuracionEntorno
