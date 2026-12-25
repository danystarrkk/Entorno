#!/usr/bin/env bash
# RigForce — VirtualBox hypervisor module (strict idempotency, guest additions)

if [[ -n "${_RIGFORCE_HYPERVISOR_VBOX_LOADED:-}" ]]; then
  return 0
fi
readonly _RIGFORCE_HYPERVISOR_VBOX_LOADED=1

hypervisor_setup() {
  local distro="${RIGFORCE_DISTRO:-unknown}"

  if [[ "$distro" == "kalighost" ]]; then
    log_skip "VirtualBox hypervisor selected on headless profile (${distro}); skipping desktop guest additions."
    return 0
  fi

  log_info "Configuring VirtualBox guest additions for ${distro}..."

  case "$distro" in
    arch)
      ensure_packages pacman virtualbox-guest-utils mesa mesa-utils
      ensure_service_enabled vboxservice.service 1
      ;;
    kali)
      ensure_packages apt-get virtualbox-guest-utils virtualbox-guest-x11 mesa-utils libgl1-mesa-dri libglx-mesa0
      ensure_service_enabled virtualbox-guest-utils.service 1
      ;;
    *)
      log_warn "Unsupported distro '${distro}' for VirtualBox package install; applying graphical config adjustments only."
      ;;
  esac

  configure_picom_backend
  enable_polybar_screenchange_reload
  update_bspwmrc_guest_agent "VBoxClient-all"
  log_ok "VirtualBox guest step completed."
}
