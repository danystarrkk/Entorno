#!/usr/bin/env bash
# RigForce — VMware hypervisor module (strict idempotency, open-vm-tools)

if [[ -n "${_RIGFORCE_HYPERVISOR_VMWARE_LOADED:-}" ]]; then
  return 0
fi
readonly _RIGFORCE_HYPERVISOR_VMWARE_LOADED=1

hypervisor_setup() {
  local distro="${RIGFORCE_DISTRO:-unknown}"

  if [[ "$distro" == "kalighost" ]]; then
    log_skip "VMware hypervisor selected on headless profile (${distro}); skipping desktop guest additions."
    return 0
  fi

  log_info "Configuring VMware guest additions (open-vm-tools) for ${distro}..."

  case "$distro" in
    arch)
      ensure_packages pacman open-vm-tools gtkmm3 mesa mesa-utils
      ensure_service_enabled vmtoolsd.service 1
      ;;
    kali)
      ensure_packages apt-get open-vm-tools open-vm-tools-desktop mesa-utils libgl1-mesa-dri libglx-mesa0
      ensure_service_enabled open-vm-tools.service 1
      ;;
    *)
      log_warn "Unsupported distro '${distro}' for VMware package install; applying graphical config adjustments only."
      ;;
  esac

  configure_picom_backend
  enable_polybar_screenchange_reload
  update_bspwmrc_guest_agent "vmware-user-suid-wrapper"
  log_ok "VMware guest step completed."
}
