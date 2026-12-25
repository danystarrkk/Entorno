#!/usr/bin/env bash
# RigForce — KVM/QEMU hypervisor module (strict idempotency, SPICE + VirtIO + dynamic resize)

if [[ -n "${_RIGFORCE_HYPERVISOR_KVM_LOADED:-}" ]]; then
  return 0
fi
readonly _RIGFORCE_HYPERVISOR_KVM_LOADED=1

hypervisor_setup() {
  local distro="${RIGFORCE_DISTRO:-unknown}"

  if [[ "$distro" == "kalighost" ]]; then
    log_skip "KVM hypervisor selected on headless profile (${distro}); skipping desktop guest additions."
    return 0
  fi

  log_info "Configuring KVM/QEMU guest additions (SPICE + VirtIO) for ${distro}..."

  case "$distro" in
    arch)
      ensure_packages pacman qemu-guest-agent spice-vdagent mesa mesa-utils xf86-input-libinput

      # Arch's spice-vdagentd.service lacks an [Install] section; add a drop-in cleanly.
      local dropin_content
      dropin_content=$(
        cat <<'EOF'
[Install]
WantedBy=multi-user.target
EOF
      )
      local before_applied="$APPLIED_COUNT"
      write_file_if_changed /etc/systemd/system/spice-vdagentd.service.d/install.conf "$dropin_content" root 0644
      if [[ "$APPLIED_COUNT" -gt "$before_applied" ]]; then
        run_as_root systemctl daemon-reload || log_warn "systemctl daemon-reload failed; continuing."
      fi

      ensure_service_enabled qemu-guest-agent.service 1
      ensure_service_enabled spice-vdagentd.service 1
      ;;
    kali)
      ensure_packages apt-get qemu-guest-agent spice-vdagent mesa-utils libgl1-mesa-dri libglx-mesa0
      ensure_service_enabled qemu-guest-agent.service 1
      ensure_service_enabled spice-vdagentd.service 1
      ;;
    *)
      log_warn "Unsupported distro '${distro}' for KVM package install; applying graphical config adjustments only."
      ;;
  esac

  configure_picom_backend
  enable_polybar_screenchange_reload
  update_bspwmrc_guest_agent "spice-vdagent"
  log_ok "KVM/QEMU guest step completed."
}
