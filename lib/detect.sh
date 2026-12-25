#!/usr/bin/env bash
# RigForce — Environment detection (distro/runtime and hypervisor)

if [[ -n "${_RIGFORCE_DETECT_LOADED:-}" ]]; then
  return 0
fi
readonly _RIGFORCE_DETECT_LOADED=1

# Internal helper: returns 0 if running inside a container (Docker/Podman/LXC/OCI).
_detect_is_container() {
  local root_prefix="${RIGFORCE_DETECT_ROOT:-}"

  if [[ -n "${RIGFORCE_FORCE_CONTAINER:-}" ]]; then
    [[ "${RIGFORCE_FORCE_CONTAINER}" == "1" ]]
    return
  fi

  if [[ -f "${root_prefix}/.dockerenv" || -f "${root_prefix}/run/.containerenv" ]]; then
    return 0
  fi

  local cgroup_file="${root_prefix}/proc/1/cgroup"
  if [[ -r "$cgroup_file" ]] && grep -qaE '(docker|containerd|kubepods|podman|lxc)' "$cgroup_file" 2>/dev/null; then
    return 0
  fi

  return 1
}

# Prints one of: arch | kali | kalighost | unknown
detect_distro() {
  local root_prefix="${RIGFORCE_DETECT_ROOT:-}"
  local os_release="${RIGFORCE_OS_RELEASE:-${root_prefix}/etc/os-release}"

  if _detect_is_container; then
    printf '%s\n' "kalighost"
    return 0
  fi

  if [[ -r "$os_release" ]]; then
    local id=""
    local id_like=""
    local line=""
    while IFS= read -r line; do
      case "$line" in
        ID=*)
          id="${line#ID=}"
          id="${id//\"/}"
          id="${id//\'/}"
          ;;
        ID_LIKE=*)
          id_like="${line#ID_LIKE=}"
          id_like="${id_like//\"/}"
          id_like="${id_like//\'/}"
          ;;
      esac
    done <"$os_release"

    id="${id,,}"
    id_like="${id_like,,}"

    if [[ "$id" == "kali" ]]; then
      printf '%s\n' "kali"
      return 0
    fi

    if [[ "$id" == "arch" || "$id" == "blackarch" || " ${id_like} " == *" arch "* ]]; then
      printf '%s\n' "arch"
      return 0
    fi
  fi

  printf '%s\n' "unknown"
}

# Prints one of: kvm | vmware | virtualbox | bare
detect_hypervisor() {
  local root_prefix="${RIGFORCE_DETECT_ROOT:-}"
  local virt=""

  # 1. Prefer systemd-detect-virt when not using a custom sysfs root for tests
  if [[ -z "$root_prefix" ]] && command -v systemd-detect-virt >/dev/null 2>&1; then
    virt="$(systemd-detect-virt --vm 2>/dev/null || true)"
    case "${virt,,}" in
      kvm | qemu | bochs)
        printf '%s\n' "kvm"
        return 0
        ;;
      vmware)
        printf '%s\n' "vmware"
        return 0
        ;;
      oracle | virtualbox)
        printf '%s\n' "virtualbox"
        return 0
        ;;
      none)
        printf '%s\n' "bare"
        return 0
        ;;
    esac
  fi

  # 2. DMI sysfs fallback
  local dmi_blob=""
  local dmi_file=""
  for dmi_file in \
    "${root_prefix}/sys/class/dmi/id/product_name" \
    "${root_prefix}/sys/class/dmi/id/sys_vendor" \
    "${root_prefix}/sys/class/dmi/id/bios_vendor" \
    "${root_prefix}/sys/class/dmi/id/board_vendor"; do
    if [[ -r "$dmi_file" ]]; then
      dmi_blob+=" $(tr '\0' ' ' <"$dmi_file" 2>/dev/null || true)"
    fi
  done

  local dmi_lower="${dmi_blob,,}"
  case "$dmi_lower" in
    *kvm* | *qemu* | *virtio* | *bochs* | *"standard pc"*)
      printf '%s\n' "kvm"
      return 0
      ;;
    *vmware*)
      printf '%s\n' "vmware"
      return 0
      ;;
    *virtualbox* | *innotek* | *oracle*)
      printf '%s\n' "virtualbox"
      return 0
      ;;
  esac

  printf '%s\n' "bare"
}

# Populates RIGFORCE_DISTRO and RIGFORCE_HYPERVISOR unless already overridden.
detect_all() {
  RIGFORCE_DISTRO="${RIGFORCE_DISTRO:-$(detect_distro)}"
  RIGFORCE_HYPERVISOR="${RIGFORCE_HYPERVISOR:-$(detect_hypervisor)}"
  export RIGFORCE_DISTRO RIGFORCE_HYPERVISOR
}
