#!/usr/bin/env bash
# RigForce — KaliGhost / Docker container module (full user/GUI apps customization, no WM stack)

if [[ -n "${_RIGFORCE_DISTRO_KALIGHOST_LOADED:-}" ]]; then
  return 0
fi
readonly _RIGFORCE_DISTRO_KALIGHOST_LOADED=1

_kalighost_any_pkg_missing() {
  local pkg
  for pkg in "$@"; do
    if ! pkg_is_installed "$pkg" apt-get; then
      return 0
    fi
  done
  return 1
}

_kalighost_install_orchis_theme() {
  local theme_name="Orchis-Dark-Compact"
  if [[ -d "${HOME}/.themes/${theme_name}" || -d "${HOME}/.local/share/themes/${theme_name}" || -d "/usr/share/themes/${theme_name}" ]]; then
    log_skip "GTK theme ${theme_name} is already installed."
    return 0
  fi

  if is_dry_run; then
    log_info "[DRY-RUN] Clone https://github.com/vinceliuice/Orchis-theme.git into temp dir and install ${theme_name}"
    record_applied
    return 0
  fi

  local orchis_dir=""
  make_tmpdir orchis_dir "rigforce-orchis"

  log_info "Installing GTK theme ${theme_name} from vinceliuice/Orchis-theme..."
  if git clone --depth=1 https://github.com/vinceliuice/Orchis-theme.git "${orchis_dir}/Orchis-theme" >/dev/null 2>&1; then
    if run_as_root "${orchis_dir}/Orchis-theme/install.sh" -d /usr/share/themes -t all -c dark -s compact --tweaks solid >/dev/null 2>&1; then
      record_applied
      log_ok "Installed GTK theme ${theme_name} -> /usr/share/themes/${theme_name}."
    else
      log_warn "Orchis-theme install.sh failed; continuing without ${theme_name}."
    fi
  else
    log_warn "Failed to clone vinceliuice/Orchis-theme; continuing without ${theme_name}."
  fi
}

distro_install_base() {
  local configs_dir="${RIGFORCE_CONFIGS_DIR:?RIGFORCE_CONFIGS_DIR is required}"
  local include_root=1
  if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    include_root=0
  fi

  log_info "Starting KaliGhost (Docker) base installation (no WM stack)..."

  # Full user/GUI app + GPU passthrough packages from origin/docker (omits WM stack & wallpapers)
  local -a cli_pkgs=(
    fonts-dejavu fonts-liberation fonts-noto fonts-noto-cjk
    fonts-noto-color-emoji fonts-noto-extra fonts-roboto fonts-open-sans
    dconf-cli libglib2.0-bin libglib2.0-dev papirus-icon-theme adwaita-icon-theme
    librsvg2-common shared-mime-info libcanberra-gtk3-module
    xdg-desktop-portal xdg-desktop-portal-gtk gvfs gvfs-common thunar
    mesa-opencl-icd ocl-icd-libopencl1 libgl1-mesa-dri libglx-mesa0
    mesa-vulkan-drivers intel-media-va-driver libvulkan1 vulkan-tools mesa-va-drivers
    kitty zsh zsh-syntax-highlighting bat lsd neovim npm ripgrep
    git curl wget unzip xclip xsel xdg-user-dirs
  )

  if _kalighost_any_pkg_missing "${cli_pkgs[@]}"; then
    run_as_root apt-get update -y
    record_applied
  else
    log_skip "All KaliGhost apt packages already installed; skipping apt-get update."
  fi

  ensure_packages apt-get "${cli_pkgs[@]}"
  install_nerd_fonts_all

  # Idempotent XDG user dirs initialization (user + root)
  if [[ -f "${HOME}/.config/user-dirs.dirs" ]]; then
    log_skip "XDG user dirs already initialized (${HOME}/.config/user-dirs.dirs)."
  elif command -v xdg-user-dirs-update >/dev/null 2>&1 || is_dry_run; then
    run_cmd xdg-user-dirs-update --force
    record_applied
  fi

  if [[ "$include_root" -eq 1 ]]; then
    if ! is_dry_run && sudo test -f /root/.config/user-dirs.dirs 2>/dev/null; then
      log_skip "Root XDG user dirs already initialized (/root/.config/user-dirs.dirs)."
    elif command -v xdg-user-dirs-update >/dev/null 2>&1 || is_dry_run; then
      run_as_root xdg-user-dirs-update --force
      record_applied
    fi
  fi

  # Always deploy KaliGhost's Kitty visual profile (origin/docker) for user & root
  local kitty_src="${configs_dir}/kitty"
  if [[ -d "${configs_dir}/profiles/kalighost/kitty" ]]; then
    kitty_src="${configs_dir}/profiles/kalighost/kitty"
  fi
  if [[ -d "$kitty_src" ]]; then
    log_info "Deploying KaliGhost Kitty configuration (${kitty_src})..."
    ensure_dir_synced "$kitty_src" "${HOME}/.config/kitty" user
    if [[ "$include_root" -eq 1 ]]; then
      ensure_root_config
      ensure_dir_synced "$kitty_src" /root/.config/kitty root
    fi
  fi

  # Deploy user Neovim configuration repository (danystarrkk/nvim)
  deploy_nvim_config

  # Install Orchis-Dark-Compact and apply GTK 3/4 dark theme + Papirus-Dark icons
  _kalighost_install_orchis_theme
  configure_gtk_dark_theme "Orchis-Dark-Compact" "Papirus-Dark" "$include_root"

  # Host GPU passthrough check (/dev/dri)
  if [[ -d /dev/dri ]]; then
    if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
      log_info "Detected /dev/dri GPU passthrough; checking video/render group membership."
      local gpu_grp
      for gpu_grp in video render; do
        ensure_user_in_group "$USER" "$gpu_grp"
      done
    fi
    if ! is_dry_run && command -v vulkaninfo >/dev/null 2>&1; then
      if vulkaninfo >/dev/null 2>&1; then
        log_ok "Vulkan GPU passthrough detected (vulkaninfo OK)."
      else
        log_warn "vulkaninfo did not detect a GPU; verify --device /dev/dri / ICD passthrough."
      fi
    fi
  fi

  log_ok "KaliGhost base step completed."
}

distro_configure_shell() {
  local configs_dir="${RIGFORCE_CONFIGS_DIR:?RIGFORCE_CONFIGS_DIR is required}"
  local include_root=1
  if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    include_root=0
  fi

  install_zsh_sudo
  deploy_shell_configs "$configs_dir" "$include_root"
}
