#!/usr/bin/env bash
# RigForce — KaliGhost / Docker headless container module (strict idempotency, no WM stack)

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

distro_install_base() {
  local configs_dir="${RIGFORCE_CONFIGS_DIR:?RIGFORCE_CONFIGS_DIR is required}"

  log_info "Starting KaliGhost (headless/container) base installation..."

  local -a cli_pkgs=(
    fonts-dejavu fonts-liberation fonts-noto fonts-noto-color-emoji
    zsh zsh-syntax-highlighting bat lsd neovim ripgrep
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

  # Optional kitty configuration preserving KaliGhost's exact visual profile (backup/docker)
  local kitty_src="${configs_dir}/kitty"
  if [[ -d "${configs_dir}/profiles/kalighost/kitty" ]]; then
    kitty_src="${configs_dir}/profiles/kalighost/kitty"
  fi
  if [[ -d "$kitty_src" ]] && {
    [[ "${RIGFORCE_INSTALL_KITTY:-0}" == "1" ]] || command -v kitty >/dev/null 2>&1 || is_dry_run
  }; then
    log_info "Checking optional kitty configuration for container terminal (${kitty_src})..."
    ensure_dir_synced "$kitty_src" "${HOME}/.config/kitty" user
    if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
      ensure_root_config
      ensure_dir_synced "$kitty_src" /root/.config/kitty root
    fi
  fi

  # Optional host GPU passthrough check (/dev/dri)
  if [[ -d /dev/dri && "${EUID:-$(id -u)}" -ne 0 ]]; then
    log_info "Detected /dev/dri GPU passthrough; checking video/render group membership."
    local gpu_grp
    for gpu_grp in video render; do
      ensure_user_in_group "$USER" "$gpu_grp"
    done
  fi

  log_ok "KaliGhost (headless) base step completed."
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
