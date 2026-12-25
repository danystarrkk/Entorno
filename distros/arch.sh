#!/usr/bin/env bash
# RigForce — Arch Linux distro module (strict idempotency)

if [[ -n "${_RIGFORCE_DISTRO_ARCH_LOADED:-}" ]]; then
  return 0
fi
readonly _RIGFORCE_DISTRO_ARCH_LOADED=1

_arch_enable_multilib() {
  if grep -qE '^[[:space:]]*\[multilib\][[:space:]]*$' /etc/pacman.conf 2>/dev/null; then
    log_skip "[multilib] is already enabled in /etc/pacman.conf."
    return 1
  fi

  log_info "Enabling [multilib] repository in /etc/pacman.conf..."
  if grep -qE '^[[:space:]]*#[[:space:]]*\[multilib\][[:space:]]*$' /etc/pacman.conf 2>/dev/null; then
    run_as_root sed -i -E '/^[[:space:]]*#[[:space:]]*\[multilib\][[:space:]]*$/,+1 s/^[[:space:]]*#[[:space:]]*//' /etc/pacman.conf
    record_applied
  else
    ensure_line_in_file "[multilib]" /etc/pacman.conf root
    ensure_line_in_file "Include = /etc/pacman.d/mirrorlist" /etc/pacman.conf root
  fi
  log_ok "Enabled [multilib] repository."
  return 0
}

_arch_install_blackarch_repo() {
  if grep -qE '^[[:space:]]*\[blackarch\][[:space:]]*$' /etc/pacman.conf 2>/dev/null; then
    log_skip "[blackarch] repository is already enabled in /etc/pacman.conf."
    return 1
  fi

  local strap_sha256="${RIGFORCE_BLACKARCH_STRAP_SHA256:-dc0737cc75d64d03e9ec2212f989f17cdcf0162c2db5980e256093e293abfb8b}"
  local strap_url="https://blackarch.org/strap.sh"

  if is_dry_run; then
    log_info "[DRY-RUN] Download ${strap_url} into temp dir, verify SHA-256 (${strap_sha256}), and run sudo ./strap.sh"
    record_applied
    return 0
  fi

  local strap_dir=""
  make_tmpdir strap_dir "rigforce-blackarch"

  log_info "Installing BlackArch repository with SHA-256 verification..."
  if (
    cd -- "$strap_dir" &&
      curl -fsSLO "$strap_url" &&
      printf '%s  strap.sh\n' "$strap_sha256" | sha256sum -c -
  ); then
    chmod +x "${strap_dir}/strap.sh"
    if (cd -- "$strap_dir" && sudo ./strap.sh); then
      record_applied
      log_ok "BlackArch repository configured."
      return 0
    else
      log_warn "strap.sh execution failed; continuing without BlackArch."
      return 1
    fi
  else
    log_warn "Failed to download or verify SHA-256 for strap.sh; continuing without BlackArch."
    return 1
  fi
}

_arch_install_yay() {
  if command -v yay >/dev/null 2>&1; then
    log_skip "yay is already installed ($(command -v yay))."
    return 0
  fi

  if is_dry_run; then
    log_info "[DRY-RUN] Clone https://aur.archlinux.org/yay.git into temp dir and build with makepkg -si --noconfirm"
    record_applied
    return 0
  fi

  local yay_dir=""
  make_tmpdir yay_dir "rigforce-yay"

  log_info "Building yay inside temporary directory (${yay_dir})..."
  git clone --depth=1 https://aur.archlinux.org/yay.git "${yay_dir}/yay"
  (
    cd -- "${yay_dir}/yay" || exit 1
    makepkg -si --noconfirm
  )
  record_applied
  log_ok "yay installed cleanly (without polluting repository)."
}

distro_install_base() {
  local configs_dir="${RIGFORCE_CONFIGS_DIR:?RIGFORCE_CONFIGS_DIR is required}"

  log_info "Starting Arch Linux base installation..."
  ensure_packages pacman base-devel git curl

  local repo_updated=0
  if _arch_install_blackarch_repo; then
    repo_updated=1
  fi
  if _arch_enable_multilib; then
    repo_updated=1
  fi
  if [[ "$repo_updated" -eq 1 ]]; then
    run_as_root pacman -Syu --noconfirm
    record_applied
  fi

  # Core Arch official packages (desktop + Xorg + pentest base; dash omitted since bspwm_resize is removed)
  local -a official_pkgs=(
    nautilus nmap arp-scan gobuster openbsd-netcat openssh openvpn rlwrap socat
    bind whois tcpdump wireshark-cli jq smbclient freerdp openldap sqlmap nikto
    john hydra hashcat metasploit impacket exploitdb python python-pipx binwalk
    7zip perl-image-exiftool wget ttf-dejavu ttf-liberation noto-fonts
    noto-fonts-emoji xdg-user-dirs mesa mesa-utils xorg-server
    xf86-input-libinput jdk21-openjdk psmisc
    dconf glib2 papirus-icon-theme net-tools flameshot xclip neovim
    xorg-xsetroot zsh bspwm sxhkd picom polybar rofi feh kitty
    zsh-syntax-highlighting bat lsd npm wmname firefox docker docker-compose
    unzip sddm arandr less tree ripgrep dunst libnotify alsa-utils
    xorg-xrandr xorg-setxkbmap
  )

  ensure_packages pacman "${official_pkgs[@]}"

  # BlackArch tools (installed individually so a single unavailable target never aborts the run)
  if is_dry_run || grep -qE '^[[:space:]]*\[blackarch\]' /etc/pacman.conf 2>/dev/null; then
    local pkg_ba
    for pkg_ba in whatweb ffuf burpsuite seclists netexec evil-winrm; do
      if ! ensure_packages pacman "$pkg_ba"; then
        log_warn "BlackArch package '${pkg_ba}' failed; continuing without it."
      fi
    done
  else
    log_skip "[blackarch] not enabled; skipping BlackArch tools."
  fi

  # Build yay in temp dir and install AUR packages individually
  _arch_install_yay
  local pkg_aur
  for pkg_aur in arc-gtk-theme i3lock-fancy-git chisel-bin; do
    if ! ensure_packages yay "$pkg_aur"; then
      log_warn "AUR package '${pkg_aur}' failed; continuing without it."
    fi
  done

  install_nerd_fonts_all
  deploy_desktop_configs "$configs_dir" 1

  # SDDM + bspwm xsession
  ensure_service_enabled sddm.service 0
  local bspwm_desktop
  bspwm_desktop=$(
    cat <<'EOF'
[Desktop Entry]
Name=bspwm
Comment=Binary space partitioning window manager
Exec=bspwm
Type=Application
EOF
  )
  write_file_if_changed /usr/share/xsessions/bspwm.desktop "$bspwm_desktop" root 0644

  # Docker service + group membership
  ensure_service_enabled docker.service 0
  ensure_user_in_group "$USER" docker

  configure_gtk_dark_theme "Arc-Dark" "Papirus-Dark" 1
  log_ok "Arch Linux base step completed."
}

distro_configure_shell() {
  local configs_dir="${RIGFORCE_CONFIGS_DIR:?RIGFORCE_CONFIGS_DIR is required}"

  install_zsh_sudo
  deploy_shell_configs "$configs_dir" 1
}
