#!/usr/bin/env bash
# RigForce — Unified modular environment installer (Arch / Kali / KaliGhost x KVM / VMware / VirtualBox / Bare)

set -Eeuo pipefail

RIGFORCE_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
RIGFORCE_CONFIGS_DIR="${RIGFORCE_ROOT}/configs"
export RIGFORCE_ROOT RIGFORCE_CONFIGS_DIR

# shellcheck source=lib/common.sh
source "${RIGFORCE_ROOT}/lib/common.sh"
# shellcheck source=lib/ui.sh
source "${RIGFORCE_ROOT}/lib/ui.sh"
# shellcheck source=lib/detect.sh
source "${RIGFORCE_ROOT}/lib/detect.sh"

_rigforce_on_sigint() {
  printf '\n' >&2
  log_warn "Interrupted by user (SIGINT)."
  exit 130
}

_rigforce_on_err() {
  local line_no="${1:-?}"
  local cmd="${2:-?}"
  log_err "Command failed at line ${line_no}: ${cmd}"
}

trap '_rigforce_on_sigint' SIGINT
trap '_rigforce_on_err "${LINENO}" "${BASH_COMMAND}"' ERR

usage() {
  cat <<'EOF'
RigForce — Modular Pentest & Desktop Environment Installer

Usage:
  ./rigforce.sh [OPTIONS]

Options:
  --distro <arch|kali|kalighost>           Target distro/runtime profile
  --hypervisor <kvm|vmware|virtualbox|bare> Target hypervisor/host profile (auto-bare for kalighost)
  --dry-run                                Simulate actions without modifying the system
  -y, --yes                                Skip interactive confirmation prompts
  --allow-root                             Allow running as root (valid for kalighost containers)
  -h, --help                               Show this help message and exit

Environment overrides:
  RIGFORCE_ALLOW_ROOT=1                    Same as --allow-root for kalighost
  RIGFORCE_NVIM_REPO=<url|"">              Override or disable Neovim config clone
  RIGFORCE_INSTALL_KITTY=1                 Deploy kitty config under kalighost

Examples:
  ./rigforce.sh
  ./rigforce.sh --distro arch --hypervisor kvm --dry-run
  ./rigforce.sh --distro kali --hypervisor vmware --yes
  ./rigforce.sh --distro kalighost --allow-root --yes
EOF
}

_validate_distro() {
  case "${1:-}" in
    arch | kali | kalighost) return 0 ;;
    *)
      log_err "Invalid distro '${1:-}'. Expected: arch | kali | kalighost."
      return 1
      ;;
  esac
}

_validate_hypervisor() {
  case "${1:-}" in
    kvm | vmware | virtualbox | bare) return 0 ;;
    *)
      log_err "Invalid hypervisor '${1:-}'. Expected: kvm | vmware | virtualbox | bare."
      return 1
      ;;
  esac
}

# Reorders a list of options so the detected default appears first (when valid).
_build_ordered_options() {
  local out_array_name="${1:?}"
  local preferred="${2:-}"
  shift 2
  local -a ordered=()
  local item

  if [[ -n "$preferred" ]]; then
    for item in "$@"; do
      if [[ "$item" == "$preferred" ]]; then
        ordered+=("$item")
      fi
    done
  fi
  for item in "$@"; do
    if [[ "$item" != "$preferred" ]]; then
      ordered+=("$item")
    fi
  done

  # shellcheck disable=SC2178
  local -n _target_ref="$out_array_name"
  _target_ref=("${ordered[@]}")
}

_start_sudo_keepalive() {
  if is_dry_run || [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    return 0
  fi

  log_info "Validating sudo credentials (one-time prompt)..."
  sudo -v

  (
    while true; do
      sudo -n true 2>/dev/null || exit 0
      sleep 60
      kill -0 "$$" 2>/dev/null || exit 0
    done
  ) &
  register_cleanup_pid "$!"
}

main() {
  local arg_distro=""
  local arg_hypervisor=""
  local auto_yes=0
  local allow_root="${RIGFORCE_ALLOW_ROOT:-0}"

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --distro)
        [[ $# -ge 2 ]] || {
          log_err "--distro requires a value."
          usage >&2
          exit 2
        }
        arg_distro="$2"
        shift 2
        ;;
      --distro=*)
        arg_distro="${1#*=}"
        shift
        ;;
      --hypervisor)
        [[ $# -ge 2 ]] || {
          log_err "--hypervisor requires a value."
          usage >&2
          exit 2
        }
        arg_hypervisor="$2"
        shift 2
        ;;
      --hypervisor=*)
        arg_hypervisor="${1#*=}"
        shift
        ;;
      --dry-run)
        RIGFORCE_DRY_RUN=1
        export RIGFORCE_DRY_RUN
        shift
        ;;
      -y | --yes)
        auto_yes=1
        shift
        ;;
      --allow-root)
        allow_root=1
        shift
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        log_err "Unknown option: $1"
        usage >&2
        exit 2
        ;;
    esac
  done

  if [[ -n "$arg_distro" ]]; then
    _validate_distro "$arg_distro"
  fi
  if [[ -n "$arg_hypervisor" ]]; then
    _validate_hypervisor "$arg_hypervisor"
  fi

  local mode_label="Live Execution"
  if is_dry_run; then
    mode_label="Dry-Run Simulation (no system changes)"
  fi
  _rigforce_ensure_exit_trap
  ui_banner_init "RigForce Installer — ${mode_label}"

  # Auto-detect when either target was omitted (kalighost always resolves hypervisor to bare)
  if [[ -z "$arg_distro" || ( -z "$arg_hypervisor" && "$arg_distro" != "kalighost" ) ]]; then
    local detected_distro detected_hypervisor
    detected_distro="$(detect_distro)"
    detected_hypervisor="$(detect_hypervisor)"
    log_info "Detected environment: distro=${detected_distro}, hypervisor=${detected_hypervisor}"

    if [[ -z "$arg_distro" ]]; then
      local -a distro_opts=()
      _build_ordered_options distro_opts "$detected_distro" arch kali kalighost
      ui_select arg_distro "Select target distro / runtime:" "${distro_opts[@]}"
    fi

    if [[ "$arg_distro" != "kalighost" && -z "$arg_hypervisor" ]]; then
      local -a hv_opts=()
      _build_ordered_options hv_opts "$detected_hypervisor" kvm vmware virtualbox bare
      ui_select arg_hypervisor "Select target hypervisor / host:" "${hv_opts[@]}"
    fi
  fi

  # KaliGhost always runs in Docker; enforce hypervisor=bare without prompting
  if [[ "$arg_distro" == "kalighost" ]]; then
    if [[ -z "$arg_hypervisor" ]]; then
      arg_hypervisor="bare"
      log_info "KaliGhost runs in Docker; skipping hypervisor selection (hypervisor=bare)."
    elif [[ "$arg_hypervisor" != "bare" ]]; then
      log_warn "KaliGhost runs in Docker; overriding --hypervisor '${arg_hypervisor}' to 'bare'."
      arg_hypervisor="bare"
    fi
  fi

  RIGFORCE_DISTRO="$arg_distro"
  RIGFORCE_HYPERVISOR="$arg_hypervisor"
  export RIGFORCE_DISTRO RIGFORCE_HYPERVISOR

  # Enforce non-root guard (root only permitted in kalighost when explicitly opted in, or dry-run)
  if ! is_dry_run; then
    if [[ "$RIGFORCE_DISTRO" == "kalighost" && "$allow_root" == "1" ]]; then
      log_warn "Running in kalighost container mode with --allow-root enabled."
    else
      require_non_root
    fi
  fi

  log_info "Execution plan:"
  log_info "  Distro     : ${RIGFORCE_DISTRO}"
  log_info "  Hypervisor : ${RIGFORCE_HYPERVISOR}"
  log_info "  Mode       : ${mode_label}"

  if [[ "$auto_yes" -eq 0 ]] && ! is_dry_run; then
    local confirm_action=""
    ui_select confirm_action "Proceed with installation?" "Yes — run RigForce" "No — cancel"
    if [[ "$confirm_action" != Yes* ]]; then
      log_warn "Installation cancelled by user."
      exit 0
    fi
  fi

  local distro_module="${RIGFORCE_ROOT}/distros/${RIGFORCE_DISTRO}.sh"
  local hypervisor_module="${RIGFORCE_ROOT}/hypervisors/${RIGFORCE_HYPERVISOR}.sh"

  if [[ ! -f "$distro_module" ]]; then
    log_err "Distro module not found: ${distro_module}"
    exit 1
  fi
  if [[ ! -f "$hypervisor_module" ]]; then
    log_err "Hypervisor module not found: ${hypervisor_module}"
    exit 1
  fi

  # shellcheck source=/dev/null
  source "$distro_module"
  # shellcheck source=/dev/null
  source "$hypervisor_module"

  _start_sudo_keepalive
  ui_clear_body

  log_info "Step 1/3: Running distro base setup (${RIGFORCE_DISTRO})..."
  distro_install_base

  log_info "Step 2/3: Running hypervisor setup (${RIGFORCE_HYPERVISOR})..."
  hypervisor_setup

  log_info "Step 3/3: Configuring unified shell (configs/shell/)..."
  distro_configure_shell

  print_summary
}

main "$@"
