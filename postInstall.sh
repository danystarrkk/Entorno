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

    sudo pacman -S --needed --noconfirm base-devel git curl

    # Anti-duplicados (S3): si BlackArch ya está habilitado, no volver a correr strap.sh.
    repoUpdated=0
    if grep -qE '^[[:space:]]*\[blackarch\][[:space:]]*$' /etc/pacman.conf; then
      echo -e "${yellowColour}[!] El repositorio BlackArch ya está habilitado, se omite strap.sh....${endColour}"
    else
      echo -e "${blueColour}[+] Instalando repositorio BlackArch...${endColour}"

      strapDir="$(mktemp -d)"
      strapSha256="dc0737cc75d64d03e9ec2212f989f17cdcf0162c2db5980e256093e293abfb8b"

      if (
        cd "${strapDir}" &&
          curl -fsSLO https://blackarch.org/strap.sh &&
          echo "${strapSha256} strap.sh" | sha256sum -c -
      ); then
        chmod +x "${strapDir}/strap.sh"
        if (cd "${strapDir}" && sudo ./strap.sh); then
          repoUpdated=1
          echo -e "${greenColour}[+] strap.sh ejecutado correctamente${endColour}"
        else
          echo -e "${yellowColour}[!] Falló la ejecución de strap.sh, se continúa sin el repositorio BlackArch....${endColour}"
        fi
      else
        echo -e "${yellowColour}[!] Falló la descarga o la verificación SHA-256 de strap.sh, se continúa sin el repositorio BlackArch....${endColour}"
      fi

      rm -rf "${strapDir}"
    fi

    # Habilitar [multilib] (requerido por BlackArch) de forma idempotente.
    if grep -qE '^[[:space:]]*\[multilib\][[:space:]]*$' /etc/pacman.conf; then
      echo -e "${yellowColour}[!] El repositorio [multilib] ya está habilitado en /etc/pacman.conf....${endColour}"
    else
      echo -e "${blueColour}[+] Habilitando repositorio [multilib] en /etc/pacman.conf...${endColour}"
      if grep -qE '^[[:space:]]*#[[:space:]]*\[multilib\][[:space:]]*$' /etc/pacman.conf; then
        sudo sed -i -E '/^[[:space:]]*#[[:space:]]*\[multilib\][[:space:]]*$/,+1 s/^[[:space:]]*#[[:space:]]*//' /etc/pacman.conf
      else
        printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' | sudo tee -a /etc/pacman.conf >/dev/null
      fi

      if grep -qE '^[[:space:]]*\[multilib\][[:space:]]*$' /etc/pacman.conf; then
        repoUpdated=1
        echo -e "${greenColour}[+] Repositorio [multilib] habilitado correctamente${endColour}"
      else
        echo -e "${yellowColour}[!] No se pudo habilitar [multilib] en /etc/pacman.conf....${endColour}"
      fi
    fi

    if [ "$repoUpdated" -eq 1 ]; then
      sudo pacman -Syu
    fi

    # Transacción pacman SOLO con paquetes de repos oficiales.
    # Stack gráfico e input KVM-QEMU (VirtIO):
    # mesa = DRI virtio-gpu/virgl + GLX, mesa-utils = glxinfo (lo usa configurarPicom),
    # xorg-server = servidor + driver modesetting (con glamor),
    # xf86-input-libinput = soporte para dispositivos de entrada VirtIO.
    # Agentes guest KVM-QEMU: qemu-guest-agent (integración con el host) y
    # spice-vdagent (SPICE: portapapeles y resolución dinámica de la VM).
    # psmisc = killall (lo usan bspwmrc y polybar/launch.sh).
    # S1: jdk21-openjdk = JDK21 binario oficial (extra), sin compilar.
    # Base hacking HTB/THM (repos oficiales Arch): VPN, shells, red/DNS, web, AD/SMB, cracking y utilidades CTF.
    sudo pacman -S --noconfirm --needed nautilus nmap arp-scan gobuster openbsd-netcat openssh openvpn rlwrap socat bind whois tcpdump wireshark-cli jq smbclient freerdp openldap sqlmap nikto john hydra hashcat metasploit impacket exploitdb python python-pipx binwalk 7zip perl-image-exiftool wget ttf-dejavu ttf-liberation noto-fonts noto-fonts-emoji xdg-user-dirs mesa mesa-utils xorg-server xf86-input-libinput jdk21-openjdk qemu-guest-agent spice-vdagent psmisc

    if grep -qE '^[[:space:]]*\[blackarch\]' /etc/pacman.conf; then
      echo -e "${blueColour}[+] Instalando herramientas de BlackArch...${endColour}"

      baFails=0
      for pkgBa in whatweb ffuf burpsuite seclists netexec evil-winrm; do
        if ! sudo pacman -S --noconfirm --needed "$pkgBa"; then
          echo -e "${yellowColour}[!] Falló el paquete BlackArch ${pkgBa}, se continúa sin él....${endColour}"
          baFails=$((baFails + 1))
        fi
      done
      if [ "$baFails" -eq 0 ]; then
        echo -e "${greenColour}[+] Repositorio y herramientas de BlackArch instalados correctamente${endColour}"
      fi
    else
      echo -e "${yellowColour}[!] El repositorio BlackArch no está habilitado en /etc/pacman.conf, se omiten sus herramientas....${endColour}"
    fi

    echo -e "${blueColour}[+] Instalando yay ${endColour}\n"

    # Anti-duplicados (S3): si yay ya está instalado, no clonar ni compilar nada.
    if command -v yay >/dev/null 2>&1; then
      echo -e "${yellowColour}    [!] Ya está instalado yay, se omite la compilación....${endColour}"
    else
      if [ ! -d "${rutaT}/yay" ]; then
        git clone https://aur.archlinux.org/yay.git "${rutaT}/yay"
      else
        echo -e "${yellowColour}    [!] Ya existe ${rutaT}/yay, se omite la clonación....${endColour}"
      fi

      cd "${rutaT}/yay"
      makepkg -si
      cd "${rutaE}"
    fi

    # SOLO paquetes de repos oficiales verificados (archlinux.org API).
    # Los AUR van en el bucle guardado de abajo: un target inexistente no debe
    # abortar esta transacción completa (misma lección que BlackArch roto).
    if yay -S --noconfirm --needed dconf glib2 papirus-icon-theme net-tools flameshot xclip neovim xorg-xsetroot zsh bspwm sxhkd picom polybar rofi feh kitty zsh-syntax-highlighting bat lsd npm wmname dash firefox docker docker-compose unzip sddm arandr less tree ripgrep maim dunst libnotify xdotool alsa-utils viewnior xorg-xrandr xorg-setxkbmap; then
      echo -e "${greenColour}    [+] Instalación de dependecias correctamente.....${endColour}"
    else
      echo -e "${redColour}    [!] Error en la Instalación de Dependencias....${endColour}"
    fi

    # Paquetes AUR uno por uno (S2): si alguno falla o no existe, aviso y continúa.
    # jdk22-graalvm-bin fuera: S1 lo reemplaza por jdk21-openjdk de repo.
    # i3lock-fancy no existe en AUR ni en repo: se usa i3lock-fancy-git (binario i3lock-fancy).
    for pkgAur in arc-gtk-theme i3lock-fancy-git chisel-bin; do
      if ! yay -S --noconfirm --needed "$pkgAur"; then
        echo -e "${yellowColour}[!] Falló el paquete AUR ${pkgAur}, se continúa sin él....${endColour}"
      fi
    done

  else
    echo -e "\n\t${redColour}[!] No se instalaran las dependecias, no se recomienda omitir este paso...  ${endColour}"
  fi

}

function configurarPicom() {
  # S4: auto-detección del backend de picom para el guest KVM-QEMU.
  # 3D real (virtio-gl / virgl) -> glx + blur dual_kawase; si no -> xrender (CPU).
  local picomConf="$rutaP/.config/picom/picom.conf"
  [ -f "$picomConf" ] || return 0

  local backend="xrender" blur="false"

  if [ -z "${DISPLAY:-}" ]; then
    sed -E -i \
      -e "s/^(backend[[:space:]]*=[[:space:]]*)\"?[a-z_]+\"?;?/\1\"${backend}\";/" \
      -e "s/^(blur-background[[:space:]]*=[[:space:]]*)\"?[a-z]+\"?;?/\1${blur};/" \
      "$picomConf"
    echo -e "${yellowColour}    [!] Picom: sin DISPLAY (TTY), se deja xrender por seguridad; dentro de X11/bspwm verifica con glxinfo -B si virtio-gl 3D esta activo....${endColour}"
    return 0
  fi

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
  else
    echo -e "${yellowColour}    [!] Picom: backend xrender sin blur (sin 3D acelerada)....${endColour}"
  fi
}

function configuracionEntorno() {

  echo -en "\n${blueColour}[2] Desea configurar el Entorno [y/n]:${endColour}" && read opt1
  opt1="${opt1:-n}"

  if [[ "$opt1" == "y" ]]; then

    echo -e "\n${turquoiseColour}[+] Configuración del Entorno: ${endColour}"

    xdg-user-dirs-update --force

    # Anti-duplicados (S3): solo descargar/descomprimir si la fuente aún no está.
    if [ -n "$(ls -A "$rutaT/fonts/HackNerdFonts" 2>/dev/null)" ]; then
      echo -e "${yellowColour}    [!] Ya están las fuentes HackNerdFonts, se omite la descarga....${endColour}"
    else
      wget -P $rutaT https://github.com/ryanoasis/nerd-fonts/releases/download/v3.4.0/Hack.zip
      mkdir -p $rutaT/fonts/HackNerdFonts
      unzip -o $rutaT/Hack.zip -d $rutaT/fonts/HackNerdFonts
      rm -rf $rutaT/Hack.zip
    fi

    if [ -n "$(ls -A "$rutaT/fonts/JetBrainsMono" 2>/dev/null)" ]; then
      echo -e "${yellowColour}    [!] Ya están las fuentes JetBrainsMono, se omite la descarga....${endColour}"
    else
      wget -P $rutaT https://github.com/ryanoasis/nerd-fonts/releases/download/v3.4.0/JetBrainsMono.zip
      mkdir -p $rutaT/fonts/JetBrainsMono
      unzip -o $rutaT/JetBrainsMono.zip -d $rutaT/fonts/JetBrainsMono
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
      git clone --depth=1 https://github.com/danystarrkk/nvim "$rutaP/.config/nvim"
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
      sudo wget -O /usr/share/zsh-sudo/sudo.plugin.zsh https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/plugins/sudo/sudo.plugin.zsh &>/dev/null
    fi
    # En Arch, spice-vdagentd.service no trae sección [Install]; el drop-in
    # permite habilitarlo con systemd sin modificar la unidad del paquete.
    sudo mkdir -p /etc/systemd/system/spice-vdagentd.service.d
    sudo tee /etc/systemd/system/spice-vdagentd.service.d/install.conf >/dev/null <<'EOF'
[Install]
WantedBy=multi-user.target
EOF
    sudo systemctl daemon-reload
    sudo systemctl enable --now qemu-guest-agent.service || echo -e "${yellowColour}[!] No se pudo habilitar qemu-guest-agent.service, se continúa....${endColour}"
    sudo systemctl enable --now spice-vdagentd.service || echo -e "${yellowColour}[!] No se pudo habilitar spice-vdagentd.service, se continúa....${endColour}"
    sudo systemctl enable docker.service || echo -e "${yellowColour}[!] No se pudo habilitar docker.service, se continúa....${endColour}"

    cd

    if [ ! -d "$HOME/powerlevel10k" ]; then
      git clone --depth=1 https://github.com/romkatv/powerlevel10k.git ~/powerlevel10k &>/dev/null
    else
      echo -e "${yellowColour}    [!] Ya existe ~/powerlevel10k, se omite la clonación....${endColour}"
    fi

    rm -rf $rutaP/.p10k.zsh
    rm -rf $rutaP/.zshrc

    cp $rutaT/files/.zshrc $HOME
    cp $rutaT/files/.p10k.zsh $HOME

    if ! sudo test -d /root/powerlevel10k; then
      sudo git clone --depth=1 https://github.com/romkatv/powerlevel10k.git /root/powerlevel10k &>/dev/null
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
    chmod +x $rutaP/.config/rofi/bin/*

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
      git clone --depth 1 https://github.com/junegunn/fzf.git ~/.fzf
    else
      echo -e "${yellowColour}    [!] Ya existe ~/.fzf, se omite la clonación....${endColour}"
    fi
    ~/.fzf/install --all

    if ! sudo test -d /root/.fzf; then
      sudo git clone --depth 1 https://github.com/junegunn/fzf.git /root/.fzf
    else
      echo -e "${yellowColour}    [!] Ya existe /root/.fzf, se omite la clonación....${endColour}"
    fi
    sudo /root/.fzf/install --all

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
