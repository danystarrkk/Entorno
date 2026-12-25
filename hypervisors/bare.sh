#!/usr/bin/env bash
# RigForce — Bare-metal host module (clean no-op)

if [[ -n "${_RIGFORCE_HYPERVISOR_BARE_LOADED:-}" ]]; then
  return 0
fi
readonly _RIGFORCE_HYPERVISOR_BARE_LOADED=1

hypervisor_setup() {
  log_skip "Bare-metal host selected — no VM guest additions required."
}
