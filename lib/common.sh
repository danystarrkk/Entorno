#!/usr/bin/env bash
# RigForce — Common runtime helpers (logging, strict idempotency, dry-run, safety guards, temp dirs)

if [[ -n "${_RIGFORCE_COMMON_LOADED:-}" ]]; then
  return 0
fi
readonly _RIGFORCE_COMMON_LOADED=1

set -euo pipefail

RIGFORCE_DRY_RUN="${RIGFORCE_DRY_RUN:-0}"
SKIPPED_COUNT="${SKIPPED_COUNT:-0}"
APPLIED_COUNT="${APPLIED_COUNT:-0}"

# Ayu Dark ANSI colors (disabled automatically when stdout/stderr is not a TTY)
if [[ -t 1 || -t 2 ]]; then
  if [[ "${COLORTERM:-}" == "truecolor" || "${COLORTERM:-}" == "24bit" ]]; then
    _RF_C_RESET=$'\033[0m'
    _RF_C_BOLD=$'\033[1m'
    _RF_C_INFO=$'\033[38;2;57;186;230m'   # Ayu Cyan   #39BAE6
    _RF_C_OK=$'\033[38;2;170;217;76m'    # Ayu Green  #AAD94C
    _RF_C_WARN=$'\033[38;2;255;180;84m'  # Ayu Gold   #FFB454
    _RF_C_ERR=$'\033[38;2;240;113;120m'  # Ayu Coral  #F07178
    _RF_C_SKIP=$'\033[38;2;99;106;114m'  # Ayu Muted  #636A72
  else
    _RF_C_RESET=$'\033[0m'
    _RF_C_BOLD=$'\033[1m'
    _RF_C_INFO=$'\033[0;36m'
    _RF_C_OK=$'\033[0;32m'
    _RF_C_WARN=$'\033[0;33m'
    _RF_C_ERR=$'\033[0;31m'
    _RF_C_SKIP=$'\033[0;90m'
  fi
else
  _RF_C_RESET=""
  _RF_C_BOLD=""
  _RF_C_INFO=""
  _RF_C_OK=""
  _RF_C_WARN=""
  _RF_C_ERR=""
  _RF_C_SKIP=""
fi

_rf_ui_guard() {
  if declare -F ui_before_output >/dev/null 2>&1; then
    ui_before_output "${1:-1}"
  fi
}

log_info() {
  _rf_ui_guard 1
  printf '%s%s[*]%s %s\n' "${_RF_C_BOLD}" "${_RF_C_INFO}" "${_RF_C_RESET}" "$*"
}

log_ok() {
  _rf_ui_guard 1
  printf '%s%s[+]%s %s\n' "${_RF_C_BOLD}" "${_RF_C_OK}" "${_RF_C_RESET}" "$*"
}

log_warn() {
  _rf_ui_guard 1
  printf '%s%s[!]%s %s\n' "${_RF_C_BOLD}" "${_RF_C_WARN}" "${_RF_C_RESET}" "$*" >&2
}

log_err() {
  _rf_ui_guard 1
  printf '%s%s[x]%s %s\n' "${_RF_C_BOLD}" "${_RF_C_ERR}" "${_RF_C_RESET}" "$*" >&2
}

log_skip() {
  SKIPPED_COUNT=$((SKIPPED_COUNT + 1))
  _rf_ui_guard 1
  printf '%s%s[SKIP]%s %s\n' "${_RF_C_BOLD}" "${_RF_C_SKIP}" "${_RF_C_RESET}" "$*"
}

record_applied() {
  APPLIED_COUNT=$((APPLIED_COUNT + 1))
}

print_summary() {
  _rf_ui_guard 2
  printf '\n'
  if is_dry_run; then
    log_ok "RigForce dry-run summary — would apply: ${APPLIED_COUNT}, skipped: ${SKIPPED_COUNT} (no changes made)."
  else
    log_ok "RigForce summary — applied: ${APPLIED_COUNT}, skipped: ${SKIPPED_COUNT}."
  fi
}

is_dry_run() {
  [[ "${RIGFORCE_DRY_RUN:-0}" == "1" ]]
}

# Executes a command or logs it when RIGFORCE_DRY_RUN=1.
run_cmd() {
  if is_dry_run; then
    local _rf_display=""
    local _rf_arg
    for _rf_arg in "$@"; do
      printf -v _rf_display '%s %q' "$_rf_display" "$_rf_arg"
    done
    log_info "[DRY-RUN]${_rf_display}"
    return 0
  fi
  "$@"
}

# Returns the effective UID (overridable via RIGFORCE_EFFECTIVE_UID in unit tests).
_rf_effective_uid() {
  printf '%s\n' "${RIGFORCE_EFFECTIVE_UID:-${EUID:-$(id -u)}}"
}

# Resolves the target username safely even when $USER is unset (Docker containers)
# or when invoked via sudo with --allow-root (prefers $SUDO_USER over root).
resolve_target_user() {
  if [[ "$(_rf_effective_uid)" -eq 0 ]]; then
    if [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]] &&
      getent passwd "${SUDO_USER}" >/dev/null 2>&1; then
      printf '%s\n' "${SUDO_USER}"
      return 0
    fi
    printf '%s\n' "root"
    return 0
  fi

  if [[ -n "${USER:-}" ]]; then
    printf '%s\n' "${USER}"
    return 0
  fi

  id -un
}

# Resolves the target user's home directory without confusing /home/<user> and /root.
resolve_target_home() {
  local target_user="${1:-$(resolve_target_user)}"
  local passwd_home=""
  passwd_home="$(getent passwd "$target_user" 2>/dev/null | cut -d: -f6 || true)"

  if [[ "$target_user" == "root" ]]; then
    if [[ -n "${HOME:-}" && "${HOME}" != "/" && "${HOME}" != /home/* ]]; then
      printf '%s\n' "${HOME}"
      return 0
    fi
    printf '%s\n' "${passwd_home:-/root}"
    return 0
  fi

  if [[ "$(_rf_effective_uid)" -eq 0 ]]; then
    if [[ -n "$passwd_home" ]]; then
      printf '%s\n' "$passwd_home"
      return 0
    fi
    printf '%s\n' "/home/${target_user}"
    return 0
  fi

  if [[ -n "${HOME:-}" && "${HOME}" != "/" && "${HOME}" != "/root" && "${HOME}" != /root/* ]]; then
    printf '%s\n' "${HOME}"
    return 0
  fi

  printf '%s\n' "${passwd_home:-/home/${target_user}}"
}

# Executes a command as <target_user> when running as root on behalf of a non-root user.
run_as_target_user() {
  local target_user="${1:?target user required}"
  local target_home="${2:?target home required}"
  shift 2

  if [[ "$(_rf_effective_uid)" -eq 0 && "$target_user" != "root" ]]; then
    if command -v sudo >/dev/null 2>&1; then
      run_cmd sudo -u "$target_user" env HOME="$target_home" "$@"
    elif command -v runuser >/dev/null 2>&1; then
      run_cmd runuser -u "$target_user" -- env HOME="$target_home" "$@"
    else
      run_cmd env HOME="$target_home" "$@"
    fi
  elif [[ "$target_home" != "${HOME:-}" ]]; then
    run_cmd env HOME="$target_home" "$@"
  else
    run_cmd "$@"
  fi
}

# Fixes ownership on <path> when running as root on behalf of a non-root user.
_rf_chown_to_target_user() {
  local path="${1:?path required}"
  local recursive="${2:-0}"

  if is_dry_run || [[ "$(_rf_effective_uid)" -ne 0 ]]; then
    return 0
  fi

  local target_user=""
  target_user="$(resolve_target_user)"
  if [[ "$target_user" == "root" ]]; then
    return 0
  fi

  local target_group=""
  target_group="$(id -gn "$target_user" 2>/dev/null || printf '%s' "$target_user")"
  if [[ "$recursive" -eq 1 ]]; then
    chown -R -- "${target_user}:${target_group}" "$path"
  else
    chown -- "${target_user}:${target_group}" "$path"
  fi
}

# Executes a privileged command via sudo when not already root.
run_as_root() {
  if [[ "$(_rf_effective_uid)" -eq 0 ]]; then
    run_cmd "$@"
  else
    run_cmd sudo "$@"
  fi
}

# Read-only root path test helper (uses direct test when root, sudo test when non-root live).
_rf_root_test() {
  local flag="${1:?}"
  local path="${2:?}"
  if is_dry_run; then
    return 1
  fi
  if [[ "$(_rf_effective_uid)" -eq 0 ]]; then
    test "$flag" "$path" 2>/dev/null
  else
    sudo test "$flag" "$path" 2>/dev/null
  fi
}

# Canonical Debian/Kali terminal & shell packages shared identically by kali and kalighost.
# shellcheck disable=SC2034
readonly -a RIGFORCE_KALI_SHELL_PKGS=(
  zsh
  zsh-syntax-highlighting
  bat
  lsd
  fzf
  git
  curl
  wget
  unzip
)

# Verifies Debian/Kali shell binaries (batcat/bat and zsh-syntax-highlighting).
verify_kali_shell_binaries() {
  if is_dry_run; then
    log_info "[DRY-RUN] Verify Debian/Kali shell binaries (zsh, lsd, bat/batcat, fzf, zsh-syntax-highlighting)"
    return 0
  fi

  if command -v batcat >/dev/null 2>&1; then
    log_info "Detected Debian/Kali binary 'batcat' (aliased to 'bat' and 'cat' in unified .zshrc)."
  elif command -v bat >/dev/null 2>&1; then
    log_info "Detected binary 'bat' (mapped dynamically in unified .zshrc)."
  else
    log_warn "Neither 'batcat' nor 'bat' found in PATH after apt install."
  fi

  if [[ -r /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
    log_info "Detected zsh-syntax-highlighting at /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh."
  else
    log_warn "zsh-syntax-highlighting script not found at /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh."
  fi
}

# Ensure the installer is NOT executed directly as root (yay/makepkg and $HOME require a normal user).
require_non_root() {
  if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    log_err "Do not run this script as root. Run it as a regular user with sudo privileges."
    return 1
  fi
}

# Tracked temporary directories & optional background PIDs cleaned automatically on EXIT.
_RIGFORCE_TMPDIRS=()
_RIGFORCE_CLEANUP_PIDS=()
_RIGFORCE_EXIT_TRAP_SET=0

_rigforce_on_exit() {
  local pid dir
  if declare -F ui_banner_teardown >/dev/null 2>&1; then
    ui_banner_teardown
  fi
  for pid in "${_RIGFORCE_CLEANUP_PIDS[@]}"; do
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
    fi
  done
  for dir in "${_RIGFORCE_TMPDIRS[@]}"; do
    if [[ -n "$dir" && -d "$dir" ]]; then
      rm -rf -- "$dir"
    fi
  done
}

_rigforce_ensure_exit_trap() {
  if [[ "${_RIGFORCE_EXIT_TRAP_SET}" -eq 0 ]]; then
    trap '_rigforce_on_exit' EXIT
    _RIGFORCE_EXIT_TRAP_SET=1
  fi
}

register_cleanup_pid() {
  local pid="${1:-}"
  if [[ -n "$pid" ]]; then
    _RIGFORCE_CLEANUP_PIDS+=("$pid")
    _rigforce_ensure_exit_trap
  fi
}

# Usage: make_tmpdir <out_var> [prefix]
# Assigns the created directory path to <out_var> in the current shell so the
# EXIT trap fires when the caller exits (never inside a command-substitution subshell).
make_tmpdir() {
  local _rf_out_var="${1:-}"
  local _rf_prefix="${2:-rigforce}"

  if [[ -z "$_rf_out_var" || ! "$_rf_out_var" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
    log_err "make_tmpdir: expected a valid output variable name (usage: make_tmpdir <var> [prefix])"
    return 1
  fi

  local _rf_tmp_path
  _rf_tmp_path="$(mktemp -d "${TMPDIR:-/tmp}/${_rf_prefix}.XXXXXX")"
  _RIGFORCE_TMPDIRS+=("$_rf_tmp_path")
  _rigforce_ensure_exit_trap

  printf -v "$_rf_out_var" '%s' "$_rf_tmp_path"
}

# Usage: install_dir_clean <src_dir> <dest_dir> [user|root]
# Idempotently replaces <dest_dir> with <src_dir> without nesting <dest_dir>/<basename>.
install_dir_clean() {
  local src="${1:-}"
  local dest="${2:-}"
  local mode="${3:-user}"

  if [[ -z "$src" || ! -d "$src" ]]; then
    log_err "install_dir_clean: source directory does not exist: ${src}"
    return 1
  fi

  if [[ -z "$dest" ]]; then
    log_err "install_dir_clean: destination directory is empty"
    return 1
  fi

  # Normalize trailing slashes (except root '/')
  local norm_dest="$dest"
  while [[ "$norm_dest" != "/" && "$norm_dest" == */ ]]; do
    norm_dest="${norm_dest%/}"
  done

  # Guard against catastrophic deletions
  case "$norm_dest" in
    "/" | "/root" | "/home" | "/etc" | "/usr" | "${HOME}" | "${HOME}/.config" | "/root/.config")
      log_err "install_dir_clean: refusing to overwrite protected path: ${norm_dest}"
      return 1
      ;;
  esac

  local parent_dir
  parent_dir="$(dirname -- "$norm_dest")"

  case "$mode" in
    user)
      if ! is_dry_run && [[ "$(_rf_effective_uid)" -eq 0 ]]; then
        local target_user target_home
        target_user="$(resolve_target_user)"
        target_home="$(resolve_target_home "$target_user")"
        run_as_target_user "$target_user" "$target_home" mkdir -p -- "$parent_dir"
      else
        run_cmd mkdir -p -- "$parent_dir"
      fi
      run_cmd rm -rf -- "$norm_dest"
      run_cmd cp -a -- "$src" "$norm_dest"
      _rf_chown_to_target_user "$norm_dest" 1
      ;;
    root)
      run_as_root mkdir -p -- "$parent_dir"
      run_as_root rm -rf -- "$norm_dest"
      run_as_root cp -a -- "$src" "$norm_dest"
      ;;
    *)
      log_err "install_dir_clean: invalid mode '${mode}' (expected 'user' or 'root')"
      return 1
      ;;
  esac
}

# Ensures /root/.config (and an optional subdirectory) exists before copying root configs.
ensure_root_config() {
  local subdir="${1:-}"
  local target="/root/.config"
  if [[ -n "$subdir" ]]; then
    target="/root/.config/${subdir}"
  fi

  if [[ -d "$target" ]]; then
    log_skip "Directory ${target} already exists."
    return 0
  fi
  if ! is_dry_run && [[ "${EUID:-$(id -u)}" -ne 0 ]] && sudo test -d "$target" 2>/dev/null; then
    log_skip "Directory ${target} already exists."
    return 0
  fi

  run_as_root mkdir -p -- "$target"
  record_applied
}

# Read-only package check (supports Arch pacman and Debian/Kali dpkg-query).
# Usage: pkg_is_installed <pkg> [pm]
pkg_is_installed() {
  local pkg="${1:-}"
  local pm="${2:-}"

  if [[ -z "$pkg" ]]; then
    return 1
  fi

  if [[ -z "$pm" ]]; then
    case "${RIGFORCE_DISTRO:-}" in
      arch) pm="pacman" ;;
      kali | kalighost) pm="apt-get" ;;
      *)
        if command -v pacman >/dev/null 2>&1; then
          pm="pacman"
        elif command -v dpkg-query >/dev/null 2>&1; then
          pm="apt-get"
        else
          return 1
        fi
        ;;
    esac
  fi

  case "$pm" in
    pacman | yay)
      command -v pacman >/dev/null 2>&1 && pacman -Q "$pkg" >/dev/null 2>&1
      ;;
    apt-get | apt | dpkg)
      command -v dpkg-query >/dev/null 2>&1 &&
        dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "install ok installed"
      ;;
    *)
      return 1
      ;;
  esac
}

# Filters out already-installed packages and invokes the package manager only for missing ones.
# Usage: ensure_packages <pm> <pkg1> [pkg2 ...]
ensure_packages() {
  local pm="${1:-}"
  shift || true
  if [[ -z "$pm" || $# -eq 0 ]]; then
    log_err "ensure_packages: usage: ensure_packages <pacman|yay|apt-get> <pkg...>"
    return 1
  fi

  local -a missing=()
  local already=0
  local pkg
  for pkg in "$@"; do
    if pkg_is_installed "$pkg" "$pm"; then
      already=$((already + 1))
    else
      missing+=("$pkg")
    fi
  done

  if [[ "${#missing[@]}" -eq 0 ]]; then
    log_skip "Packages already installed via ${pm} (${already} checked)."
    return 0
  fi

  if [[ "$already" -gt 0 ]]; then
    log_info "${pm}: ${already} package(s) already installed; installing ${#missing[@]} missing."
  fi

  case "$pm" in
    pacman)
      run_as_root pacman -S --noconfirm --needed "${missing[@]}" || return $?
      ;;
    yay)
      run_cmd yay -S --noconfirm --needed "${missing[@]}" || return $?
      ;;
    apt-get | apt)
      run_as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y "${missing[@]}" || return $?
      ;;
    *)
      log_err "ensure_packages: unsupported package manager '${pm}'"
      return 1
      ;;
  esac
  record_applied
}

# Ensures a systemd service is enabled (and optionally active when start_now=1).
# Usage: ensure_service_enabled <service> [start_now=0]
ensure_service_enabled() {
  local svc="${1:-}"
  local start_now="${2:-0}"

  if [[ -z "$svc" ]]; then
    log_err "ensure_service_enabled: service name required"
    return 1
  fi

  if command -v systemctl >/dev/null 2>&1; then
    local enabled=0 active=0
    if systemctl is-enabled "$svc" >/dev/null 2>&1; then
      enabled=1
    fi
    if [[ "$start_now" -eq 0 ]] || systemctl is-active "$svc" >/dev/null 2>&1; then
      active=1
    fi
    if [[ "$enabled" -eq 1 && "$active" -eq 1 ]]; then
      log_skip "Service ${svc} already enabled$([[ "$start_now" -eq 1 ]] && printf ' and active')."
      return 0
    fi
  fi

  local rc=0
  if [[ "$start_now" -eq 1 ]]; then
    run_as_root systemctl enable --now "$svc" || rc=$?
  else
    run_as_root systemctl enable "$svc" || rc=$?
  fi

  if [[ "$rc" -eq 0 ]]; then
    record_applied
  else
    log_warn "Could not enable service ${svc}; continuing."
  fi
}

# Ensures a user belongs to a given group.
# Usage: ensure_user_in_group <user> <group>
ensure_user_in_group() {
  local user="${1:-}"
  local group="${2:-}"

  if [[ -z "$user" || -z "$group" ]]; then
    log_err "ensure_user_in_group: usage: ensure_user_in_group <user> <group>"
    return 1
  fi

  if id -nG "$user" 2>/dev/null | grep -qw "$group"; then
    log_skip "User ${user} is already in group ${group}."
    return 0
  fi

  if ! is_dry_run && ! getent group "$group" >/dev/null 2>&1; then
    log_warn "Group '${group}' does not exist; skipping usermod for ${user}."
    return 0
  fi

  if run_as_root usermod -aG "$group" "$user"; then
    record_applied
  else
    log_warn "Could not add ${user} to group ${group}; continuing."
  fi
}

# Ensures <dst> matches <src> byte-for-byte; copies atomically only when missing or different.
# Usage: ensure_file_synced <src> <dst> [mode=0644] [owner=user|root]
ensure_file_synced() {
  local src="${1:-}"
  local dst="${2:-}"
  local mode="${3:-0644}"
  local owner="${4:-user}"

  if [[ -z "$src" || ! -f "$src" ]]; then
    log_err "ensure_file_synced: source file does not exist: ${src}"
    return 1
  fi
  if [[ -z "$dst" ]]; then
    log_err "ensure_file_synced: destination path is empty"
    return 1
  fi

  # Read-only comparison (never triggers sudo in dry-run)
  if [[ -f "$dst" && -r "$dst" ]] && cmp -s -- "$src" "$dst"; then
    log_skip "File ${dst} is already up to date."
    return 0
  fi
  if [[ "$owner" == "root" ]] && ! is_dry_run && [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    if sudo test -f "$dst" 2>/dev/null && sudo cmp -s -- "$src" "$dst" 2>/dev/null; then
      log_skip "File ${dst} is already up to date."
      return 0
    fi
  fi

  local parent_dir
  parent_dir="$(dirname -- "$dst")"
  local tmp_dst="${dst}.rigforce.$$.tmp"

  if is_dry_run; then
    log_info "[DRY-RUN] Sync file ${src} -> ${dst} (mode=${mode}, owner=${owner})"
    record_applied
    return 0
  fi

  case "$owner" in
    user)
      if [[ "$(_rf_effective_uid)" -eq 0 ]]; then
        local target_user target_home
        target_user="$(resolve_target_user)"
        target_home="$(resolve_target_home "$target_user")"
        run_as_target_user "$target_user" "$target_home" mkdir -p -- "$parent_dir"
      else
        mkdir -p -- "$parent_dir"
      fi
      install -m "$mode" -- "$src" "$tmp_dst"
      mv -f -- "$tmp_dst" "$dst"
      _rf_chown_to_target_user "$dst" 0
      ;;
    root)
      run_as_root mkdir -p -- "$parent_dir"
      run_as_root install -m "$mode" -- "$src" "$tmp_dst"
      run_as_root mv -f -- "$tmp_dst" "$dst"
      ;;
    *)
      log_err "ensure_file_synced: invalid owner '${owner}' (expected 'user' or 'root')"
      return 1
      ;;
  esac
  record_applied
}

# Ensures <dst> directory matches <src>; skips when diff -rq reports identical content.
# Usage: ensure_dir_synced <src> <dst> [owner=user|root]
ensure_dir_synced() {
  local src="${1:-}"
  local dst="${2:-}"
  local owner="${3:-user}"

  if [[ -z "$src" || ! -d "$src" ]]; then
    log_err "ensure_dir_synced: source directory does not exist: ${src}"
    return 1
  fi
  if [[ -z "$dst" ]]; then
    log_err "ensure_dir_synced: destination path is empty"
    return 1
  fi

  if [[ -d "$dst" && -r "$dst" ]] && diff -rq -- "$src" "$dst" >/dev/null 2>&1; then
    log_skip "Directory ${dst} is already synced."
    return 0
  fi
  if [[ "$owner" == "root" ]] && ! is_dry_run && [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    if sudo test -d "$dst" 2>/dev/null && sudo diff -rq -- "$src" "$dst" >/dev/null 2>&1; then
      log_skip "Directory ${dst} is already synced."
      return 0
    fi
  fi

  install_dir_clean "$src" "$dst" "$owner"
  record_applied
}

# Ensures exact <line> exists in <file>; skips if already present.
# Usage: ensure_line_in_file <line> <file> [owner=user|root]
ensure_line_in_file() {
  local line="${1:-}"
  local file="${2:-}"
  local owner="${3:-user}"

  if [[ -z "$file" ]]; then
    log_err "ensure_line_in_file: file path is required"
    return 1
  fi

  if [[ -f "$file" && -r "$file" ]] && grep -Fxq -- "$line" "$file"; then
    log_skip "Line already present in ${file}: ${line}"
    return 0
  fi
  if [[ "$owner" == "root" ]] && ! is_dry_run && [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    if sudo test -f "$file" 2>/dev/null && sudo grep -Fxq -- "$line" "$file" 2>/dev/null; then
      log_skip "Line already present in ${file}: ${line}"
      return 0
    fi
  fi

  if is_dry_run; then
    log_info "[DRY-RUN] Append line '${line}' -> ${file} (${owner})"
    record_applied
    return 0
  fi

  local parent_dir
  parent_dir="$(dirname -- "$file")"
  case "$owner" in
    user)
      mkdir -p -- "$parent_dir"
      printf '%s\n' "$line" >>"$file"
      ;;
    root)
      run_as_root mkdir -p -- "$parent_dir"
      if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
        printf '%s\n' "$line" >>"$file"
      else
        printf '%s\n' "$line" | sudo tee -a "$file" >/dev/null
      fi
      ;;
    *)
      log_err "ensure_line_in_file: invalid owner '${owner}' (expected 'user' or 'root')"
      return 1
      ;;
  esac
  record_applied
}

# Resolves the preferred zsh binary path, preferring entries present in /etc/shells.
_resolve_zsh_bin() {
  local detected=""
  detected="$(command -v zsh 2>/dev/null || true)"

  local -a candidates=()
  if [[ -n "$detected" ]]; then
    candidates+=("$detected")
  fi
  candidates+=("/usr/bin/zsh" "/bin/zsh")

  local candidate
  if [[ -r /etc/shells ]]; then
    for candidate in "${candidates[@]}"; do
      if [[ -x "$candidate" ]] && grep -Fxq "$candidate" /etc/shells 2>/dev/null; then
        printf '%s\n' "$candidate"
        return 0
      fi
    done
  fi

  for candidate in "${candidates[@]}"; do
    if [[ -x "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done

  printf '%s\n' "/usr/bin/zsh"
}

# Ensures a user's login shell matches <shell_path> (resolving symlinks like /bin/zsh vs /usr/bin/zsh).
# Usage: ensure_default_shell <user> <shell_path>
ensure_default_shell() {
  local user="${1:-}"
  local shell_path="${2:-}"

  if [[ -z "$user" || -z "$shell_path" ]]; then
    log_err "ensure_default_shell: usage: ensure_default_shell <user> <shell_path>"
    return 1
  fi

  local current_shell=""
  current_shell="$(getent passwd "$user" 2>/dev/null | cut -d: -f7 || true)"

  if [[ -n "$current_shell" ]]; then
    if [[ "$current_shell" == "$shell_path" ]]; then
      log_skip "Default shell for ${user} is already ${current_shell}."
      return 0
    fi
    local real_cur real_target
    real_cur="$(readlink -f "$current_shell" 2>/dev/null || printf '%s' "$current_shell")"
    real_target="$(readlink -f "$shell_path" 2>/dev/null || printf '%s' "$shell_path")"
    if [[ "$real_cur" == "$real_target" ]]; then
      log_skip "Default shell for ${user} is already ${current_shell} (-> ${real_target})."
      return 0
    fi
  fi

  if is_dry_run; then
    run_as_root chsh -s "$shell_path" "$user"
    record_applied
    return 0
  fi

  if run_as_root chsh -s "$shell_path" "$user"; then
    record_applied
  elif command -v usermod >/dev/null 2>&1 && run_as_root usermod -s "$shell_path" "$user"; then
    log_warn "chsh failed for ${user}; updated default shell via usermod -s ${shell_path}."
    record_applied
  else
    log_err "Failed to change default shell for ${user} to ${shell_path}."
    return 1
  fi
}

# Writes content to <target_file> atomically only when missing or different.
# Usage: write_file_if_changed <target_file> <content> [owner=user|root] [mode=0644]
write_file_if_changed() {
  local target_file="${1:-}"
  local content="${2:-}"
  local owner="${3:-user}"
  local mode="${4:-0644}"

  local tmp_write_dir=""
  make_tmpdir tmp_write_dir "rigforce-file"
  local staging="${tmp_write_dir}/content"
  printf '%s\n' "$content" >"$staging"

  ensure_file_synced "$staging" "$target_file" "$mode" "$owner"
}

# Downloads and installs a single Nerd Font into /usr/share/fonts/<dirname> using make_tmpdir.
# Returns 0 if installed (or would install in dry-run), 1 if skipped.
install_nerd_font() {
  local font_label="${1:?font label required}"
  local font_url="${2:?font url required}"
  local font_dir_name="${3:?target dirname required}"
  local dest_dir="/usr/share/fonts/${font_dir_name}"

  if [[ -d "$dest_dir" ]] && [[ -n "$(ls -A "$dest_dir" 2>/dev/null || true)" ]]; then
    log_skip "Font ${font_label} already installed in ${dest_dir}."
    return 1
  fi

  if is_dry_run; then
    log_info "[DRY-RUN] Download ${font_url} into temp dir and install to ${dest_dir}"
    record_applied
    return 0
  fi

  local tmp_font_dir=""
  make_tmpdir tmp_font_dir "rigforce-font"

  log_info "Downloading Nerd Font: ${font_label}..."
  curl -fsSL -o "${tmp_font_dir}/font.zip" "$font_url"
  mkdir -p -- "${tmp_font_dir}/extracted"
  unzip -qo "${tmp_font_dir}/font.zip" -d "${tmp_font_dir}/extracted"
  install_dir_clean "${tmp_font_dir}/extracted" "$dest_dir" root
  record_applied
  log_ok "Installed Nerd Font ${font_label} -> ${dest_dir}"
  return 0
}

# Installs Hack and JetBrainsMono Nerd Fonts independently and refreshes font cache if needed.
install_nerd_fonts_all() {
  local nf_version="${RIGFORCE_NERDFONTS_VERSION:-v3.4.0}"
  local updated=0

  if install_nerd_font "Hack Nerd Font" \
    "https://github.com/ryanoasis/nerd-fonts/releases/download/${nf_version}/Hack.zip" \
    "HackNerdFonts"; then
    updated=1
  fi

  if install_nerd_font "JetBrainsMono Nerd Font" \
    "https://github.com/ryanoasis/nerd-fonts/releases/download/${nf_version}/JetBrainsMono.zip" \
    "JetBrainsMono"; then
    updated=1
  fi

  if [[ "$updated" -eq 1 ]]; then
    if is_dry_run || command -v fc-cache >/dev/null 2>&1; then
      run_as_root fc-cache -fv
    fi
  fi
}

# Atomically installs the Oh-My-Zsh sudo plugin into /usr/share/zsh-sudo/sudo.plugin.zsh.
install_zsh_sudo() {
  local target="/usr/share/zsh-sudo/sudo.plugin.zsh"
  local url="https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/plugins/sudo/sudo.plugin.zsh"

  if [[ -s "$target" ]]; then
    log_skip "zsh-sudo plugin already installed at ${target}."
    return 0
  fi

  if is_dry_run; then
    log_info "[DRY-RUN] Atomically download ${url} -> ${target}"
    record_applied
    return 0
  fi

  local tmp_plugin_dir=""
  make_tmpdir tmp_plugin_dir "rigforce-zsh-sudo"
  local tmp_file="${tmp_plugin_dir}/sudo.plugin.zsh"

  log_info "Downloading zsh-sudo plugin atomically..."
  curl -fsSL -o "$tmp_file" "$url"
  if [[ ! -s "$tmp_file" ]]; then
    log_err "Downloaded zsh-sudo plugin is empty."
    return 1
  fi

  run_as_root mkdir -p -- /usr/share/zsh-sudo
  run_as_root install -m 0644 -- "$tmp_file" "$target"
  record_applied
  log_ok "Installed zsh-sudo plugin -> ${target}"
}

# Generates a fallback .fzf.zsh using system-installed fzf (e.g. apt fzf on Debian/Kali)
# if upstream ~/.fzf/install fails inside a container.
_write_system_fzf_zsh_fallback() {
  local fzf_rc="${1:?}"
  local owner="${2:-user}"
  local content=""

  if [[ -r /usr/share/doc/fzf/examples/key-bindings.zsh || -r /usr/share/doc/fzf/examples/completion.zsh ]]; then
    content=$(
      cat <<'EOF'
# Generated by RigForce fallback (Debian/Kali system fzf package)
[[ -r /usr/share/doc/fzf/examples/completion.zsh ]] && source /usr/share/doc/fzf/examples/completion.zsh
[[ -r /usr/share/doc/fzf/examples/key-bindings.zsh ]] && source /usr/share/doc/fzf/examples/key-bindings.zsh
EOF
    )
  elif command -v fzf >/dev/null 2>&1; then
    content=$(
      cat <<'EOF'
# Generated by RigForce fallback (system fzf --zsh)
if (( $+commands[fzf] )); then
  source <(fzf --zsh 2>/dev/null || true)
fi
EOF
    )
  else
    return 1
  fi

  write_file_if_changed "$fzf_rc" "$content" "$owner" 0644
}

# Deploys unified configs/shell/{.zshrc,.p10k.zsh}, Powerlevel10k, fzf, and default zsh shell.
deploy_shell_configs() {
  local configs_dir="${1:?configs dir required}"
  local include_root="${2:-1}"
  local shell_src="${configs_dir}/shell"

  if [[ ! -f "${shell_src}/.zshrc" || ! -f "${shell_src}/.p10k.zsh" ]]; then
    log_err "Unified shell configs missing in ${shell_src}"
    return 1
  fi

  local target_user target_home
  target_user="$(resolve_target_user)"
  target_home="$(resolve_target_home "$target_user")"

  # User Powerlevel10k (verify actual theme file to avoid false-positive skips on empty dirs)
  if [[ -f "${target_home}/powerlevel10k/powerlevel10k.zsh-theme" ]]; then
    log_skip "${target_home}/powerlevel10k already installed."
  else
    if ! is_dry_run && [[ -d "${target_home}/powerlevel10k" ]]; then
      rm -rf -- "${target_home}/powerlevel10k"
    fi
    run_as_target_user "$target_user" "$target_home" \
      git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "${target_home}/powerlevel10k"
    record_applied
  fi

  # User fzf (clone + bindings; verify executable install script and non-empty .fzf.zsh)
  if [[ -x "${target_home}/.fzf/install" ]]; then
    log_skip "${target_home}/.fzf already cloned."
  else
    if ! is_dry_run && [[ -d "${target_home}/.fzf" ]]; then
      rm -rf -- "${target_home}/.fzf"
    fi
    if run_as_target_user "$target_user" "$target_home" \
      git clone --depth=1 https://github.com/junegunn/fzf.git "${target_home}/.fzf"; then
      record_applied
    else
      log_warn "Failed to clone fzf into ${target_home}/.fzf; will use system fzf fallback if available."
    fi
  fi
  if [[ -s "${target_home}/.fzf.zsh" ]]; then
    log_skip "${target_home}/.fzf.zsh already generated."
  elif is_dry_run || [[ -x "${target_home}/.fzf/install" ]]; then
    if run_as_target_user "$target_user" "$target_home" \
      "${target_home}/.fzf/install" --key-bindings --completion --no-update-rc; then
      record_applied
    else
      log_warn "${target_home}/.fzf/install failed; falling back to system fzf zsh integration."
      _write_system_fzf_zsh_fallback "${target_home}/.fzf.zsh" user || true
    fi
  else
    _write_system_fzf_zsh_fallback "${target_home}/.fzf.zsh" user || true
  fi

  # Sync unified user dotfiles
  ensure_file_synced "${shell_src}/.zshrc" "${target_home}/.zshrc" 0644 user
  ensure_file_synced "${shell_src}/.p10k.zsh" "${target_home}/.p10k.zsh" 0644 user

  # Ensure target user default shell is zsh
  local zsh_bin=""
  zsh_bin="$(_resolve_zsh_bin)"
  ensure_default_shell "$target_user" "$zsh_bin"

  # Root shell parity (when requested and primary target is not already root at /root)
  if [[ "$include_root" -eq 1 && "$target_user" != "root" && "$target_home" != "/root" ]]; then
    ensure_root_config

    if _rf_root_test -f /root/powerlevel10k/powerlevel10k.zsh-theme; then
      log_skip "/root/powerlevel10k already installed."
    else
      if _rf_root_test -d /root/powerlevel10k; then
        run_as_root rm -rf -- /root/powerlevel10k
      fi
      run_as_root git clone --depth=1 https://github.com/romkatv/powerlevel10k.git /root/powerlevel10k
      record_applied
    fi

    if _rf_root_test -x /root/.fzf/install; then
      log_skip "/root/.fzf already cloned."
    else
      if _rf_root_test -d /root/.fzf; then
        run_as_root rm -rf -- /root/.fzf
      fi
      if run_as_root git clone --depth=1 https://github.com/junegunn/fzf.git /root/.fzf; then
        record_applied
      else
        log_warn "Failed to clone fzf into /root/.fzf; will use system fzf fallback if available."
      fi
    fi

    if _rf_root_test -s /root/.fzf.zsh; then
      log_skip "/root/.fzf.zsh already generated."
    elif is_dry_run || _rf_root_test -x /root/.fzf/install; then
      if run_as_root env HOME=/root /root/.fzf/install --key-bindings --completion --no-update-rc; then
        record_applied
      else
        log_warn "/root/.fzf/install failed; falling back to system fzf zsh integration."
        _write_system_fzf_zsh_fallback /root/.fzf.zsh root || true
      fi
    else
      _write_system_fzf_zsh_fallback /root/.fzf.zsh root || true
    fi

    ensure_file_synced "${shell_src}/.zshrc" /root/.zshrc 0644 root
    ensure_file_synced "${shell_src}/.p10k.zsh" /root/.p10k.zsh 0644 root
    ensure_default_shell root "$zsh_bin"
  fi
}

# Clones the user's Neovim configuration repository idempotently.
deploy_nvim_config() {
  local nvim_repo="${RIGFORCE_NVIM_REPO:-https://github.com/danystarrkk/nvim}"
  if [[ -z "$nvim_repo" ]]; then
    log_skip "RIGFORCE_NVIM_REPO is empty; skipping Neovim config clone."
    return 0
  fi

  local target_user target_home
  target_user="$(resolve_target_user)"
  target_home="$(resolve_target_home "$target_user")"

  if [[ -d "${target_home}/.config/nvim" ]]; then
    log_skip "${target_home}/.config/nvim already exists."
  else
    if run_as_target_user "$target_user" "$target_home" \
      git clone --depth=1 "$nvim_repo" "${target_home}/.config/nvim"; then
      record_applied
    else
      log_warn "Failed to clone Neovim config (${nvim_repo}); continuing."
    fi
  fi
}

# Deploys graphical desktop configs (bspwm, sxhkd, kitty, picom, polybar, rofi, wallpapers, nvim).
deploy_desktop_configs() {
  local configs_dir="${1:?configs dir required}"
  local include_root="${2:-1}"

  if [[ -f "${HOME}/.config/user-dirs.dirs" ]]; then
    log_skip "XDG user dirs already initialized (${HOME}/.config/user-dirs.dirs)."
  elif command -v xdg-user-dirs-update >/dev/null 2>&1 || is_dry_run; then
    run_cmd xdg-user-dirs-update --force
    record_applied
  fi

  if [[ -f "${HOME}/.config/bin/target" ]]; then
    log_skip "Target file ${HOME}/.config/bin/target already exists."
  else
    run_cmd mkdir -p -- "${HOME}/.config/bin"
    run_cmd touch -- "${HOME}/.config/bin/target"
    record_applied
  fi

  local component
  for component in bspwm sxhkd kitty picom polybar rofi; do
    if [[ -d "${configs_dir}/${component}" ]]; then
      ensure_dir_synced "${configs_dir}/${component}" "${HOME}/.config/${component}" user
    fi
  done

  if [[ "$include_root" -eq 1 && -d "${configs_dir}/kitty" ]]; then
    ensure_root_config
    ensure_dir_synced "${configs_dir}/kitty" /root/.config/kitty root
  fi

  # Ensure helper scripts are executable only if any lack +x
  if ! is_dry_run; then
    local script_dir
    for script_dir in "${HOME}/.config/bspwm/scripts" "${HOME}/.config/rofi/bin"; do
      if [[ -d "$script_dir" ]]; then
        local non_exec
        non_exec="$(find "$script_dir" -maxdepth 1 -type f ! -perm -u+x 2>/dev/null || true)"
        if [[ -n "$non_exec" ]]; then
          find "$script_dir" -maxdepth 1 -type f -exec chmod +x {} +
          record_applied
        fi
      fi
    done
  fi

  # Locale-safe wallpapers sync (supports both XDG PICTURES and $HOME/Pictures/wallpapers)
  if [[ -d "${configs_dir}/wallpapers" ]]; then
    local pictures_dir="${HOME}/Pictures"
    if command -v xdg-user-dir >/dev/null 2>&1; then
      local xdg_pic
      xdg_pic="$(xdg-user-dir PICTURES 2>/dev/null || true)"
      if [[ -n "$xdg_pic" && "$xdg_pic" != "$HOME" ]]; then
        pictures_dir="$xdg_pic"
      fi
    fi
    ensure_dir_synced "${configs_dir}/wallpapers" "${pictures_dir}/wallpapers" user
    if [[ "${pictures_dir}" != "${HOME}/Pictures" ]]; then
      ensure_dir_synced "${configs_dir}/wallpapers" "${HOME}/Pictures/wallpapers" user
    fi
  fi

  # Optional Neovim config repository
  deploy_nvim_config
}

# Sets a gsettings key only if its current value differs.
_ensure_gsetting() {
  local schema="${1:?}"
  local key="${2:?}"
  local value="${3:?}"

  if ! command -v gsettings >/dev/null 2>&1; then
    if is_dry_run; then
      log_info "[DRY-RUN] gsettings set ${schema} ${key} '${value}'"
      record_applied
    fi
    return 0
  fi

  local current=""
  current="$(gsettings get "$schema" "$key" 2>/dev/null || true)"
  if [[ "$current" == "'${value}'" || "$current" == "$value" ]]; then
    log_skip "gsettings ${schema} ${key} is already '${value}'."
    return 0
  fi

  if run_cmd gsettings set "$schema" "$key" "$value" 2>/dev/null; then
    record_applied
  else
    log_warn "gsettings ${key} unavailable (no active DBus session); continuing."
  fi
}

# Configures GTK 3/4 dark theme for user and root without contradictory QT_STYLE_OVERRIDE.
configure_gtk_dark_theme() {
  local gtk_theme="${1:-Arc-Dark}"
  local icon_theme="${2:-Papirus-Dark}"
  local include_root="${3:-1}"

  local gtk_ini
  gtk_ini=$(
    cat <<EOF
[Settings]
gtk-application-prefer-dark-theme=1
gtk-theme-name=${gtk_theme}
gtk-icon-theme-name=${icon_theme}
EOF
  )

  local target_user target_home
  target_user="$(resolve_target_user)"
  target_home="$(resolve_target_home "$target_user")"

  _ensure_gsetting org.gnome.desktop.interface color-scheme prefer-dark
  _ensure_gsetting org.gnome.desktop.interface gtk-theme "$gtk_theme"
  _ensure_gsetting org.gnome.desktop.interface icon-theme "$icon_theme"

  write_file_if_changed "${target_home}/.config/gtk-3.0/settings.ini" "$gtk_ini" user 0644
  write_file_if_changed "${target_home}/.config/gtk-4.0/settings.ini" "$gtk_ini" user 0644

  if [[ "$include_root" -eq 1 && "$target_user" != "root" && "$target_home" != "/root" ]]; then
    ensure_root_config "gtk-3.0"
    ensure_root_config "gtk-4.0"
    write_file_if_changed /root/.config/gtk-3.0/settings.ini "$gtk_ini" root 0644
    write_file_if_changed /root/.config/gtk-4.0/settings.ini "$gtk_ini" root 0644
  fi

  ensure_line_in_file "QT_QPA_PLATFORMTHEME=gtk3" /etc/environment root
  ensure_line_in_file "GTK_THEME=${gtk_theme}" /etc/environment root
}

# Auto-detects 3D acceleration and tunes ~/.config/picom/picom.conf only when values differ.
configure_picom_backend() {
  local picom_conf="${HOME}/.config/picom/picom.conf"

  local backend="xrender"
  local blur="false"

  if [[ -n "${DISPLAY:-}" ]] && command -v glxinfo >/dev/null 2>&1; then
    local glx_out=""
    glx_out="$(glxinfo -B 2>/dev/null || true)"
    if grep -qi "direct rendering: yes" <<<"$glx_out" &&
      ! grep -qiE "llvmpipe|softpipe" <<<"$glx_out"; then
      backend="glx"
      blur="true"
    fi
  fi

  if [[ -f "$picom_conf" ]]; then
    if grep -qE "^backend[[:space:]]*=[[:space:]]*\"${backend}\";[[:space:]]*$" "$picom_conf" &&
      grep -qE "^blur-background[[:space:]]*=[[:space:]]*${blur};[[:space:]]*$" "$picom_conf"; then
      log_skip "Picom already configured (backend=${backend}, blur-background=${blur})."
      return 0
    fi
  elif ! is_dry_run; then
    log_skip "Picom config not present at ${picom_conf}; skipping backend tuning."
    return 0
  fi

  if is_dry_run; then
    log_info "[DRY-RUN] Tune ${picom_conf} -> backend=\"${backend}\", blur-background=${blur}"
    record_applied
    return 0
  fi

  sed -E -i \
    -e "s/^(backend[[:space:]]*=[[:space:]]*)\"?[a-z_]+\"?;?/\1\"${backend}\";/" \
    -e "s/^(blur-background[[:space:]]*=[[:space:]]*)\"?[a-z]+\"?;?/\1${blur};/" \
    "$picom_conf"
  record_applied

  if [[ "$backend" == "glx" ]]; then
    log_ok "Picom configured with backend=glx + blur (3D acceleration detected)."
  else
    log_warn "Picom configured with backend=xrender without blur (no 3D or no active DISPLAY)."
  fi
}

# Enables screenchange-reload = true in ~/.config/polybar/config.ini only if not already set.
enable_polybar_screenchange_reload() {
  local polybar_conf="${HOME}/.config/polybar/config.ini"

  if [[ -f "$polybar_conf" ]]; then
    if grep -qE '^[[:space:]]*screenchange-reload[[:space:]]*=[[:space:]]*true[[:space:]]*$' "$polybar_conf"; then
      log_skip "Polybar screenchange-reload is already enabled in ${polybar_conf}."
      return 0
    fi
  elif ! is_dry_run; then
    log_skip "Polybar config not present at ${polybar_conf}; skipping."
    return 0
  fi

  if is_dry_run; then
    log_info "[DRY-RUN] Enable screenchange-reload = true in ${polybar_conf}"
    record_applied
    return 0
  fi

  if grep -qE '^[[:space:]]*screenchange-reload[[:space:]]*=' "$polybar_conf"; then
    sed -E -i 's/^([[:space:]]*screenchange-reload[[:space:]]*=[[:space:]]*).*/\1true/' "$polybar_conf"
    record_applied
  else
    ensure_line_in_file "screenchange-reload = true" "$polybar_conf" user
  fi
  log_ok "Enabled screenchange-reload = true in ${polybar_conf}"
}

# Updates the guest-agent autostart line in ~/.config/bspwm/bspwmrc only if not already configured.
update_bspwmrc_guest_agent() {
  local agent_cmd="${1:?agent command required}"
  local bspwmrc="${HOME}/.config/bspwm/bspwmrc"
  local proc_name="${agent_cmd%% *}"
  local desired_line="pgrep -x ${proc_name} >/dev/null || ${agent_cmd} &"

  if [[ -f "$bspwmrc" ]]; then
    local has_desired=0 has_foreign=0
    if grep -qxF "$desired_line" "$bspwmrc"; then
      has_desired=1
    fi
    local other
    for other in spice-vdagent vmware-user-suid-wrapper vmtoolsd VBoxClient-all; do
      if [[ "$other" != "$proc_name" ]] && grep -q "$other" "$bspwmrc"; then
        has_foreign=1
      fi
    done
    if [[ "$has_desired" -eq 1 && "$has_foreign" -eq 0 ]]; then
      log_skip "Guest agent '${agent_cmd}' already configured in ${bspwmrc}."
      return 0
    fi
  elif ! is_dry_run; then
    log_skip "bspwmrc not present at ${bspwmrc}; skipping guest agent update."
    return 0
  fi

  if is_dry_run; then
    log_info "[DRY-RUN] Configure guest agent '${agent_cmd}' in ${bspwmrc}"
    record_applied
    return 0
  fi

  sed -E -i \
    -e '/spice-vdagent/d' \
    -e '/vmware-user-suid-wrapper/d' \
    -e '/vmtoolsd/d' \
    -e '/VBoxClient-all/d' \
    "$bspwmrc"

  printf '\n# Guest VM agent (managed by RigForce)\n%s\n' "$desired_line" >>"$bspwmrc"
  record_applied
  log_ok "Configured guest agent '${agent_cmd}' in ${bspwmrc}"
}
