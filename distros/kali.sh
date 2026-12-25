#!/usr/bin/env bash
# RigForce — Kali Linux distro module (strict idempotency, desktop VM / bare-metal)

if [[ -n "${_RIGFORCE_DISTRO_KALI_LOADED:-}" ]]; then
  return 0
fi
readonly _RIGFORCE_DISTRO_KALI_LOADED=1

_kali_any_pkg_missing() {
  local pkg
  for pkg in "$@"; do
    if ! pkg_is_installed "$pkg" apt-get; then
      return 0
    fi
  done
  return 1
}

distro_install_base() {
  local configs_dir="${RIGFORCE_CONFIGS_DIR:?RIGFORCE_CONFIGS_DIR is required}"

  log_info "Starting Kali Linux base installation..."

  local -a font_pkgs=(
    fonts-dejavu fonts-liberation fonts-noto fonts-noto-cjk
    fonts-noto-color-emoji fonts-noto-extra fonts-roboto fonts-open-sans
  )

  # Core Kali desktop packages (hypervisor guest additions live in hypervisors/*.sh;
  # shell/terminal base lives in RIGFORCE_KALI_SHELL_PKGS shared with kalighost)
  local -a desktop_pkgs=(
    dconf-cli libglib2.0-bin arc-theme papirus-icon-theme flameshot
    pocl-opencl-icd xclip xsel neovim x11-xserver-utils bspwm sxhkd picom
    polybar rofi feh kitty npm
    suckless-tools libglib2.0-dev docker.io docker-compose arandr ripgrep
    mesa-utils libgl1-mesa-dri libglx-mesa0 xdg-user-dirs dunst
    libnotify-bin alsa-utils i3lock-fancy x11-xkb-utils
  )

  if _kali_any_pkg_missing "${RIGFORCE_KALI_SHELL_PKGS[@]}" "${font_pkgs[@]}" "${desktop_pkgs[@]}"; then
    run_as_root apt-get update -y
    record_applied
  else
    log_skip "All Kali apt packages already installed; skipping apt-get update."
  fi

  ensure_packages apt-get "${RIGFORCE_KALI_SHELL_PKGS[@]}"
  verify_kali_shell_binaries
  ensure_packages apt-get "${font_pkgs[@]}"
  ensure_packages apt-get "${desktop_pkgs[@]}"

  install_nerd_fonts_all
  ensure_root_config
  deploy_desktop_configs "$configs_dir" 1

  # Preserve Kali's exact Kitty palette/opacity (origin/main) and Polybar OS icon
  if [[ -d "${configs_dir}/profiles/kali/kitty" ]]; then
    ensure_dir_synced "${configs_dir}/profiles/kali/kitty" "${HOME}/.config/kitty" user
    ensure_dir_synced "${configs_dir}/profiles/kali/kitty" /root/.config/kitty root
  fi

  local polybar_mods="${HOME}/.config/polybar/modules.ini"
  if [[ -f "$polybar_mods" ]] && grep -q '' "$polybar_mods"; then
    log_skip "Kali icon already configured in ${polybar_mods}."
  elif is_dry_run; then
    log_info "[DRY-RUN] Set Kali icon in ${polybar_mods}"
    record_applied
  elif [[ -f "$polybar_mods" ]]; then
    sed -i 's/󰣇//' "$polybar_mods"
    record_applied
  fi

  # Docker service + group membership
  ensure_service_enabled docker.service 0
  ensure_user_in_group "$(resolve_target_user)" docker

  configure_gtk_dark_theme "Arc-Dark" "Papirus-Dark" 1
  log_ok "Kali Linux base step completed."
}

distro_configure_shell() {
  local configs_dir="${RIGFORCE_CONFIGS_DIR:?RIGFORCE_CONFIGS_DIR is required}"

  install_zsh_sudo
  deploy_shell_configs "$configs_dir" 1
}
