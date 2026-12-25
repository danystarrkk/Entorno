#!/usr/bin/env bash
# RigForce — Verification suite (syntax, shellcheck, structural checks, idempotency unit tests, --dry-run matrix)

set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PASS_COUNT=0
FAIL_COUNT=0

pass() {
  PASS_COUNT=$((PASS_COUNT + 1))
  printf '[PASS] %s\n' "$*"
}

fail() {
  FAIL_COUNT=$((FAIL_COUNT + 1))
  printf '[FAIL] %s\n' "$*" >&2
}

run_check() {
  local label="$1"
  shift
  if "$@"; then
    pass "$label"
  else
    fail "$label"
  fi
}

check_no_legacy_duplicates() {
  [[ ! -e postInstall.sh && ! -e configs/files && ! -e configs/files_root && ! -e configs/bspwm/scripts/bspwm_resize ]]
}

check_sxhkd_super_p() {
  local count
  count="$(grep -cE '^super \+ p$' configs/sxhkd/sxhkdrc || true)"
  [[ "$count" -eq 0 ]] && grep -qE '^super \+ shift \+ p$' configs/sxhkd/sxhkdrc
}

check_sxhkd_burp() {
  ! grep -q 'Burpsuite-Professional' configs/sxhkd/sxhkdrc &&
    grep -qE '^[[:space:]]+burpsuite$' configs/sxhkd/sxhkdrc
}

check_powermenu_clean() {
  ! grep -qE '(mpc -q|[$]DIR)' configs/rofi/bin/powermenu
}

check_polybar_config() {
  grep -qE '^screenchange-reload[[:space:]]*=[[:space:]]*true$' configs/polybar/config.ini &&
    ! grep -q '^font-3' configs/polybar/config.ini
}

check_polybar_modules() {
  ! grep -q '^ws-icon-6' configs/polybar/modules.ini &&
    ! grep -q '%H:%M %p' configs/polybar/modules.ini
}

check_no_kvantum_override() {
  ! grep -rqE '^[^#]*QT_STYLE_OVERRIDE=kvantum' rigforce.sh lib/ distros/ hypervisors/
}

check_visual_profiles() {
  [[ -f configs/kitty/color.ini &&
    -f configs/profiles/kali/kitty/color.ini &&
    -f configs/profiles/kalighost/kitty/color.ini ]]
}

check_gitkeep_mode() {
  [[ ! -x configs/polybar/.gitkeep ]]
}

check_common_unit() {
  local tmp_path
  tmp_path="$(
    bash -euo pipefail -c '
      source lib/common.sh
      make_tmpdir d rf-verify
      mkdir -p "$d/src" "$d/dest"
      printf ok > "$d/src/f"
      install_dir_clean "$d/src" "$d/dest/app" user
      install_dir_clean "$d/src" "$d/dest/app" user
      [[ -f "$d/dest/app/f" && ! -d "$d/dest/app/src" ]]
      if install_dir_clean "$d/src" /root/.config user 2>/dev/null; then exit 1; fi
      printf "%s" "$d"
    '
  )"
  [[ -n "$tmp_path" && ! -d "$tmp_path" ]]
}

check_detect_unit() {
  (
    set -euo pipefail
    # shellcheck source=lib/common.sh
    source lib/common.sh
    # shellcheck source=lib/detect.sh
    source lib/detect.sh
    local fx=""
    make_tmpdir fx rf-detect-verify
    mkdir -p "$fx/arch/etc" "$fx/arch/sys/class/dmi/id" \
      "$fx/kali/etc" "$fx/kali/sys/class/dmi/id" \
      "$fx/docker/sys/class/dmi/id"
    printf 'ID=arch\n' >"$fx/arch/etc/os-release"
    printf 'Standard PC (Q35)\n' >"$fx/arch/sys/class/dmi/id/product_name"
    printf 'ID=kali\n' >"$fx/kali/etc/os-release"
    printf 'VMware Virtual Platform\n' >"$fx/kali/sys/class/dmi/id/product_name"
    touch "$fx/docker/.dockerenv"
    printf 'VirtualBox\n' >"$fx/docker/sys/class/dmi/id/product_name"

    [[ "$(RIGFORCE_DETECT_ROOT="$fx/arch" detect_distro)" == "arch" ]]
    [[ "$(RIGFORCE_DETECT_ROOT="$fx/arch" detect_hypervisor)" == "kvm" ]]
    [[ "$(RIGFORCE_DETECT_ROOT="$fx/kali" detect_distro)" == "kali" ]]
    [[ "$(RIGFORCE_DETECT_ROOT="$fx/kali" detect_hypervisor)" == "vmware" ]]
    [[ "$(RIGFORCE_DETECT_ROOT="$fx/docker" detect_distro)" == "kalighost" ]]
    [[ "$(RIGFORCE_DETECT_ROOT="$fx/docker" detect_hypervisor)" == "virtualbox" ]]
  )
}

check_ensure_file_synced_unit() {
  (
    set -euo pipefail
    # shellcheck source=lib/common.sh
    source lib/common.sh
    local fx=""
    make_tmpdir fx rf-file-sync
    printf 'hello-v1\n' >"$fx/src.conf"

    # First pass applies
    ensure_file_synced "$fx/src.conf" "$fx/out/dst.conf" 0644 user >/dev/null
    [[ "$APPLIED_COUNT" -eq 1 && "$SKIPPED_COUNT" -eq 0 ]]
    cmp -s "$fx/src.conf" "$fx/out/dst.conf"

    # Second pass skips with 0 rewrites (inode unchanged)
    local inode_before inode_after second_out
    inode_before="$(stat -c '%i' "$fx/out/dst.conf")"
    second_out="$(ensure_file_synced "$fx/src.conf" "$fx/out/dst.conf" 0644 user)"
    inode_after="$(stat -c '%i' "$fx/out/dst.conf")"
    [[ "$second_out" == *"[SKIP]"* && "$inode_before" == "$inode_after" ]]
    # Re-run in current shell to assert counters
    ensure_file_synced "$fx/src.conf" "$fx/out/dst.conf" 0644 user >/dev/null
    [[ "$APPLIED_COUNT" -eq 1 && "$SKIPPED_COUNT" -eq 1 ]]

    # Changing source triggers atomic update
    printf 'hello-v2\n' >"$fx/src.conf"
    ensure_file_synced "$fx/src.conf" "$fx/out/dst.conf" 0644 user >/dev/null
    [[ "$APPLIED_COUNT" -eq 2 && "$SKIPPED_COUNT" -eq 1 ]]
    cmp -s "$fx/src.conf" "$fx/out/dst.conf"
  )
}

check_ensure_dir_synced_unit() {
  (
    set -euo pipefail
    # shellcheck source=lib/common.sh
    source lib/common.sh
    local fx=""
    make_tmpdir fx rf-dir-sync
    mkdir -p "$fx/src/sub"
    printf 'a\n' >"$fx/src/a.txt"
    printf 'b\n' >"$fx/src/sub/b.txt"

    # First pass applies
    ensure_dir_synced "$fx/src" "$fx/dst" user >/dev/null
    [[ "$APPLIED_COUNT" -eq 1 && "$SKIPPED_COUNT" -eq 0 ]]

    # Second pass skips with 0 rewrites
    local inode_before inode_after out2
    inode_before="$(stat -c '%i' "$fx/dst/a.txt")"
    out2="$(ensure_dir_synced "$fx/src" "$fx/dst" user)"
    inode_after="$(stat -c '%i' "$fx/dst/a.txt")"
    [[ "$out2" == *"[SKIP]"* && "$inode_before" == "$inode_after" ]]
    ensure_dir_synced "$fx/src" "$fx/dst" user >/dev/null
    [[ "$APPLIED_COUNT" -eq 1 && "$SKIPPED_COUNT" -eq 1 ]]

    # Modify source -> re-syncs cleanly
    printf 'changed\n' >"$fx/src/a.txt"
    ensure_dir_synced "$fx/src" "$fx/dst" user >/dev/null
    [[ "$APPLIED_COUNT" -eq 2 && "$SKIPPED_COUNT" -eq 1 ]]
    cmp -s "$fx/src/a.txt" "$fx/dst/a.txt"
  )
}

check_ensure_line_in_file_unit() {
  (
    set -euo pipefail
    # shellcheck source=lib/common.sh
    source lib/common.sh
    local fx=""
    make_tmpdir fx rf-line-sync

    ensure_line_in_file "GTK_THEME=Arc-Dark" "$fx/env" user >/dev/null
    [[ "$APPLIED_COUNT" -eq 1 && "$SKIPPED_COUNT" -eq 0 ]]

    local out2
    out2="$(ensure_line_in_file "GTK_THEME=Arc-Dark" "$fx/env" user)"
    [[ "$out2" == *"[SKIP]"* ]]
    ensure_line_in_file "GTK_THEME=Arc-Dark" "$fx/env" user >/dev/null
    [[ "$APPLIED_COUNT" -eq 1 && "$SKIPPED_COUNT" -eq 1 ]]
    [[ "$(grep -Fxce 'GTK_THEME=Arc-Dark' "$fx/env")" -eq 1 ]]
  )
}

check_ensure_packages_mock_unit() {
  (
    set -euo pipefail
    # shellcheck source=lib/common.sh
    source lib/common.sh
    local fx=""
    make_tmpdir fx rf-pkg-mock
    mkdir -p "$fx/bin"

    # Mock sudo (pass-through)
    cat >"$fx/bin/sudo" <<'EOF'
#!/usr/bin/env bash
exec "$@"
EOF

    # Mock pacman: git and zsh are installed; nmap is missing
    cat >"$fx/bin/pacman" <<EOF
#!/usr/bin/env bash
if [[ "\$1" == "-Q" ]]; then
  case "\$2" in
    git | zsh) exit 0 ;;
    *) exit 1 ;;
  esac
fi
printf '%s\n' "\$*" >> "${fx}/pacman.log"
EOF

    # Mock dpkg-query + apt-get: bat is installed; lsd is missing
    cat >"$fx/bin/dpkg-query" <<'EOF'
#!/usr/bin/env bash
pkg="${!#}"
if [[ "$pkg" == "bat" ]]; then
  printf 'install ok installed\n'
  exit 0
fi
exit 1
EOF

    cat >"$fx/bin/apt-get" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "${fx}/apt.log"
EOF

    chmod +x "$fx/bin/sudo" "$fx/bin/pacman" "$fx/bin/dpkg-query" "$fx/bin/apt-get"
    # shellcheck disable=SC2030
    PATH="${fx}/bin:${PATH}"

    # Arch pacman: only missing 'nmap' should be passed
    ensure_packages pacman git zsh nmap >/dev/null
    [[ "$APPLIED_COUNT" -eq 1 && "$SKIPPED_COUNT" -eq 0 ]]
    grep -q 'nmap' "$fx/pacman.log"
    if grep -qE '\b(git|zsh)\b' "$fx/pacman.log"; then exit 1; fi

    # Arch pacman: all installed -> skip without invoking pacman -S
    : >"$fx/pacman.log"
    ensure_packages pacman git zsh >/dev/null
    [[ "$APPLIED_COUNT" -eq 1 && "$SKIPPED_COUNT" -eq 1 ]]
    [[ ! -s "$fx/pacman.log" ]]

    # Kali dpkg/apt-get: only missing 'lsd' should be passed
    ensure_packages apt-get bat lsd >/dev/null
    [[ "$APPLIED_COUNT" -eq 2 && "$SKIPPED_COUNT" -eq 1 ]]
    grep -q 'lsd' "$fx/apt.log"
    if grep -qE '\bbat\b' "$fx/apt.log"; then exit 1; fi

    # Kali dpkg/apt-get: all installed -> skip without invoking apt-get
    : >"$fx/apt.log"
    ensure_packages apt-get bat >/dev/null
    [[ "$APPLIED_COUNT" -eq 2 && "$SKIPPED_COUNT" -eq 2 ]]
    [[ ! -s "$fx/apt.log" ]]
  )
}

check_second_pass_zero_rewrites() {
  (
    set -euo pipefail
    # shellcheck source=lib/common.sh
    source lib/common.sh
    local fx=""
    make_tmpdir fx rf-pass2
    # shellcheck disable=SC2030
    export HOME="$fx/home"
    mkdir -p "$HOME/.config/picom" "$HOME/.config/polybar" "$HOME/.config/bspwm"
    cp configs/picom/picom.conf "$HOME/.config/picom/picom.conf"
    cp configs/polybar/config.ini "$HOME/.config/polybar/config.ini"
    cp configs/bspwm/bspwmrc "$HOME/.config/bspwm/bspwmrc"

    # Pass 1 (live in isolated $HOME)
    ensure_file_synced configs/shell/.zshrc "$HOME/.zshrc" 0644 user >/dev/null
    ensure_file_synced configs/shell/.p10k.zsh "$HOME/.p10k.zsh" 0644 user >/dev/null
    ensure_dir_synced configs/kitty "$HOME/.config/kitty" user >/dev/null
    ensure_line_in_file "GTK_THEME=Arc-Dark" "$fx/env" user >/dev/null
    DISPLAY="" configure_picom_backend >/dev/null 2>&1
    enable_polybar_screenchange_reload >/dev/null
    update_bspwmrc_guest_agent "spice-vdagent" >/dev/null
    [[ "$APPLIED_COUNT" -ge 5 ]]

    # Pass 2 (strict idempotency check in dry-run + live: 0 applied, all skipped)
    APPLIED_COUNT=0
    SKIPPED_COUNT=0
    RIGFORCE_DRY_RUN=1
    local pass2_out=""
    pass2_out="$(
      ensure_file_synced configs/shell/.zshrc "$HOME/.zshrc" 0644 user
      ensure_file_synced configs/shell/.p10k.zsh "$HOME/.p10k.zsh" 0644 user
      ensure_dir_synced configs/kitty "$HOME/.config/kitty" user
      ensure_line_in_file "GTK_THEME=Arc-Dark" "$fx/env" user
      DISPLAY="" configure_picom_backend
      enable_polybar_screenchange_reload
      update_bspwmrc_guest_agent "spice-vdagent"
    )"
    [[ "$pass2_out" == *"[SKIP]"* && "$pass2_out" != *"[DRY-RUN]"* ]]

    # Verify counters directly in current shell on Pass 2
    ensure_file_synced configs/shell/.zshrc "$HOME/.zshrc" 0644 user >/dev/null
    ensure_file_synced configs/shell/.p10k.zsh "$HOME/.p10k.zsh" 0644 user >/dev/null
    ensure_dir_synced configs/kitty "$HOME/.config/kitty" user >/dev/null
    ensure_line_in_file "GTK_THEME=Arc-Dark" "$fx/env" user >/dev/null
    DISPLAY="" configure_picom_backend >/dev/null
    enable_polybar_screenchange_reload >/dev/null
    update_bspwmrc_guest_agent "spice-vdagent" >/dev/null
    [[ "$APPLIED_COUNT" -eq 0 && "$SKIPPED_COUNT" -eq 7 ]]
  )
}

check_kalighost_skips_hypervisor() {
  (
    set -euo pipefail
    # shellcheck source=lib/common.sh
    source lib/common.sh
    local fx=""
    make_tmpdir fx rf-kalighost-hv
    mkdir -p "$fx/docker"
    touch "$fx/docker/.dockerenv"

    # 1. CLI: --distro kalighost without --hypervisor must not prompt and resolves to bare
    local out_cli=""
    out_cli="$(./rigforce.sh --distro kalighost --dry-run </dev/null 2>&1)"
    [[ "$out_cli" != *"Select target hypervisor"* ]]
    [[ "$out_cli" == *"skipping hypervisor selection (hypervisor=bare)"* ]]
    [[ "$out_cli" == *"Hypervisor : bare"* ]]
    [[ "$out_cli" == *"dry-run summary"* ]]

    # 2. CLI: --distro kalighost with non-bare --hypervisor must warn and force bare
    local out_override=""
    out_override="$(./rigforce.sh --distro kalighost --hypervisor kvm --dry-run </dev/null 2>&1)"
    [[ "$out_override" == *"overriding --hypervisor 'kvm' to 'bare'"* ]]
    [[ "$out_override" == *"Hypervisor : bare"* ]]
    [[ "$out_override" != *"Hypervisor : kvm"* ]]

    # 3. Interactive (non-TTY): selecting kalighost must skip hypervisor menu and resolve to bare
    local out_interactive=""
    out_interactive="$(printf '1\n' | RIGFORCE_DETECT_ROOT="$fx/docker" ./rigforce.sh --dry-run 2>&1)"
    [[ "$out_interactive" == *"Select target distro / runtime:"* ]]
    [[ "$out_interactive" != *"Select target hypervisor"* ]]
    [[ "$out_interactive" == *"skipping hypervisor selection (hypervisor=bare)"* ]]
    [[ "$out_interactive" == *"Hypervisor : bare"* ]]
    [[ "$out_interactive" == *"dry-run summary"* ]]
  )
}

check_kalighost_full_profile_dry_run() {
  (
    set -euo pipefail
    # shellcheck source=lib/common.sh
    source lib/common.sh
    local fx=""
    make_tmpdir fx rf-kalighost-profile
    mkdir -p "$fx/home"

    # Run kalighost --dry-run against a clean fake HOME to verify every expected step deterministically
    local out=""
    out="$(HOME="$fx/home" ./rigforce.sh --distro kalighost --dry-run </dev/null 2>&1)"

    # Must include nvim clone, kitty profile, Orchis/Papirus GTK theme, shell/p10k/fzf/zsh-sudo
    [[ "$out" == *"https://github.com/danystarrkk/nvim"* ]]
    [[ "$out" == *".config/kitty"* ]]
    [[ "$out" == *"Orchis-Dark-Compact"* ]]
    [[ "$out" == *"Papirus-Dark"* ]]
    [[ "$out" == *"gtk-3.0/settings.ini"* ]]
    [[ "$out" == *"gtk-4.0/settings.ini"* ]]
    [[ "$out" == *"powerlevel10k"* ]]
    [[ "$out" == *".fzf"* ]]
    [[ "$out" == *"zsh-sudo"* ]]
    [[ "$out" == *"dry-run summary"* ]]

    # Must NOT deploy WM layer or wallpapers
    [[ "$out" != *".config/bspwm"* ]]
    [[ "$out" != *".config/picom"* ]]
    [[ "$out" != *".config/sxhkd"* ]]
    [[ "$out" != *".config/polybar"* ]]
    [[ "$out" != *"wallpapers"* ]]

    # Verify restored shell customizations in configs/shell/{.zshrc,.p10k.zsh}
    grep -q 'alias xrun="env GDK_BACKEND=x11 _JAVA_AWT_WM_NONREPARENTING=1"' configs/shell/.zshrc
    grep -q '^sinDB()' configs/shell/.zshrc
    grep -q 'awtkick.jar' configs/shell/.zshrc
    grep -q 'mkdir -p -- nmap content exploits burp' configs/shell/.zshrc
    grep -q 'touch -- notas.md' configs/shell/.zshrc
    grep -q 'POWERLEVEL9K_DIRENV_FOREGROUND=#81a1c1' configs/shell/.p10k.zsh
  )
}

check_kalighost_shell_parity_dry_run() {
  (
    set -euo pipefail
    # shellcheck source=lib/common.sh
    source lib/common.sh
    local fx=""
    make_tmpdir fx rf-kalighost-shell
    mkdir -p "$fx/home" "$fx/bin"

    # Mock getent so default shell reports /bin/bash and ensure_default_shell must plan chsh -> zsh
    cat >"$fx/bin/getent" <<EOF
#!/usr/bin/env bash
if [[ "\$1" == "passwd" ]]; then
  printf '%s:x:1000:1000::%s:/bin/bash\n' "\$2" "${fx}/home"
  exit 0
fi
exec /usr/bin/getent "\$@"
EOF
    # Mock dpkg-query so apt packages report as missing (deterministic dry-run package assertions)
    cat >"$fx/bin/dpkg-query" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    chmod +x "$fx/bin/getent" "$fx/bin/dpkg-query"

    # shellcheck disable=SC2031
    local test_path="${fx}/bin:${PATH}"

    local mode out
    for mode in "default" "allow-root"; do
      local -a extra_args=()
      if [[ "$mode" == "allow-root" ]]; then
        extra_args=(--allow-root)
      fi

      # Run with unset USER (Docker container edge case) and clean HOME
      out="$(env -u USER PATH="$test_path" HOME="$fx/home" \
        ./rigforce.sh --distro kalighost --dry-run "${extra_args[@]}" </dev/null 2>&1)"

      # Required terminal/shell packages
      [[ "$out" == *"apt-get install -y"* ]]
      [[ "$out" == *" zsh"* ]]
      [[ "$out" == *" lsd"* ]]
      [[ "$out" == *" bat"* ]]
      [[ "$out" == *" fzf"* ]]
      [[ "$out" == *" zsh-syntax-highlighting"* ]]
      [[ "$out" == *" git"* ]]
      [[ "$out" == *" curl"* ]]
      [[ "$out" == *" wget"* ]]

      # Required shell customization steps
      [[ "$out" == *"https://github.com/romkatv/powerlevel10k.git"* ]]
      [[ "$out" == *"https://github.com/junegunn/fzf.git"* ]]
      [[ "$out" == *".fzf/install"* ]]
      [[ "$out" == *"sudo.plugin.zsh"* ]]
      [[ "$out" == *"${fx}/home/.zshrc"* ]]
      [[ "$out" == *"${fx}/home/.p10k.zsh"* ]]
      [[ "$out" == *"chsh -s"* && "$out" == *"zsh"* ]]
      [[ "$out" == *"dry-run summary"* ]]
    done

    # Verify Debian/Kali batcat -> bat alias and zsh-syntax-highlighting path in unified .zshrc
    grep -q 'alias bat="batcat"' configs/shell/.zshrc
    grep -q '/usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh' configs/shell/.zshrc

    # Behavioral check in isolated interactive zsh when only batcat & lsd exist
    if command -v zsh >/dev/null 2>&1; then
      mkdir -p "$fx/zsh_bin" "$fx/zsh_home" "$fx/zsh_sys"
      cp configs/shell/.zshrc "$fx/zsh_home/.zshrc"
      printf '#!/usr/bin/env bash\nexit 0\n' >"$fx/zsh_bin/batcat"
      printf '#!/usr/bin/env bash\nexit 0\n' >"$fx/zsh_bin/lsd"
      chmod +x "$fx/zsh_bin/batcat" "$fx/zsh_bin/lsd"
      local tool tool_path
      for tool in zsh env grep awk xargs tr sort head mkdir touch cat rm mv dircolors find; do
        tool_path="$(command -v "$tool" 2>/dev/null || true)"
        if [[ -n "$tool_path" ]]; then
          ln -sf "$tool_path" "$fx/zsh_sys/$tool"
        fi
      done
      local zsh_out=""
      zsh_out="$(env -i HOME="$fx/zsh_home" ZDOTDIR="$fx/zsh_home" \
        PATH="$fx/zsh_bin:$fx/zsh_sys" TERM=xterm-256color \
        "$fx/zsh_sys/zsh" -o NO_GLOBAL_RCS -ic 'alias bat; alias cat; alias ls' </dev/null 2>&1)"
      [[ "$zsh_out" == *"bat=batcat"* ]]
      [[ "$zsh_out" == *"cat=batcat"* ]]
      [[ "$zsh_out" == *"ls='lsd --group-dirs=first'"* ]]
    fi

    # Verify empty powerlevel10k/.fzf dirs do NOT produce false-positive [SKIP]
    mkdir -p "$fx/home/powerlevel10k" "$fx/home/.fzf"
    : >"$fx/home/.fzf.zsh"
    local empty_dir_out=""
    empty_dir_out="$(
      PATH="$test_path" HOME="$fx/home" RIGFORCE_DRY_RUN=1 \
        bash -euo pipefail -c '
          source lib/common.sh
          deploy_shell_configs "$PWD/configs" 0
        ' 2>&1
    )"
    [[ "$empty_dir_out" == *"https://github.com/romkatv/powerlevel10k.git"* ]]
    [[ "$empty_dir_out" == *"https://github.com/junegunn/fzf.git"* ]]
    [[ "$empty_dir_out" == *".fzf/install"* ]]
  )
}

check_target_identity_unit() {
  (
    set -euo pipefail
    # shellcheck source=lib/common.sh
    source lib/common.sh

    local fx=""
    make_tmpdir fx rf-identity
    mkdir -p "$fx/bin"
    cat >"$fx/bin/getent" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "passwd" && "$2" == "kali" ]]; then
  printf 'kali:x:1000:1000::/home/kali:/bin/bash\n'
  exit 0
fi
if [[ "$1" == "passwd" && "$2" == "root" ]]; then
  printf 'root:x:0:0::/root:/bin/bash\n'
  exit 0
fi
exec /usr/bin/getent "$@"
EOF
    chmod +x "$fx/bin/getent"
    # shellcheck disable=SC2031
    local test_path="${fx}/bin:${PATH}"

    # Unset USER must fall back cleanly to id -un
    local u_unset=""
    u_unset="$(env -u USER bash -euo pipefail -c 'source lib/common.sh; resolve_target_user')"
    [[ "$u_unset" == "$(id -un)" ]]

    # Simulated root + SUDO_USER=kali must resolve target user=kali and target home=/home/kali
    local u_sudo="" h_sudo=""
    u_sudo="$(PATH="$test_path" RIGFORCE_EFFECTIVE_UID=0 SUDO_USER=kali USER=root HOME=/root \
      bash -euo pipefail -c 'source lib/common.sh; resolve_target_user')"
    h_sudo="$(PATH="$test_path" RIGFORCE_EFFECTIVE_UID=0 SUDO_USER=kali USER=root HOME=/root \
      bash -euo pipefail -c 'source lib/common.sh; resolve_target_home "$1"' _ "$u_sudo")"
    [[ "$u_sudo" == "kali" && "$h_sudo" == "/home/kali" ]]

    # Simulated native root container (no SUDO_USER, HOME=/) must resolve user=root and home=/root
    local u_root="" h_root=""
    u_root="$(PATH="$test_path" RIGFORCE_EFFECTIVE_UID=0 SUDO_USER="" USER="" HOME="/" \
      bash -euo pipefail -c 'source lib/common.sh; resolve_target_user')"
    h_root="$(PATH="$test_path" RIGFORCE_EFFECTIVE_UID=0 SUDO_USER="" USER="" HOME="/" \
      bash -euo pipefail -c 'source lib/common.sh; resolve_target_home "$1"' _ "$u_root")"
    [[ "$u_root" == "root" && "$h_root" == "/root" ]]

    # Root without SUDO_USER but inherited HOME=/home/kali (e.g. su without -) must NOT write to /home/kali
    local u_su="" h_su=""
    u_su="$(PATH="$test_path" RIGFORCE_EFFECTIVE_UID=0 SUDO_USER="" USER="kali" HOME="/home/kali" \
      bash -euo pipefail -c 'source lib/common.sh; resolve_target_user')"
    h_su="$(PATH="$test_path" RIGFORCE_EFFECTIVE_UID=0 SUDO_USER="" USER="kali" HOME="/home/kali" \
      bash -euo pipefail -c 'source lib/common.sh; resolve_target_home "$1"' _ "$u_su")"
    [[ "$u_su" == "root" && "$h_su" == "/root" ]]

    # Non-root user with inherited HOME=/root must resolve to /home/kali, not /root
    local h_nonroot=""
    h_nonroot="$(PATH="$test_path" RIGFORCE_EFFECTIVE_UID=1000 SUDO_USER="" USER="kali" HOME="/root" \
      bash -euo pipefail -c 'source lib/common.sh; resolve_target_home kali')"
    [[ "$h_nonroot" == "/home/kali" ]]
  )
}

check_kalighost_optional_pkg_fallback_unit() {
  (
    set -euo pipefail
    # shellcheck source=lib/common.sh
    source lib/common.sh
    # shellcheck source=distros/kalighost.sh
    source distros/kalighost.sh

    local fx=""
    make_tmpdir fx rf-kalighost-optpkg
    mkdir -p "$fx/bin"
    cat >"$fx/bin/dpkg-query" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    cat >"$fx/bin/sudo" <<'EOF'
#!/usr/bin/env bash
exec "$@"
EOF
    cat >"$fx/bin/apt-get" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "${fx}/apt.log"
local_arg=""
for local_arg in "\$@"; do
  if [[ "\$local_arg" == "intel-media-va-driver" ]]; then
    exit 100
  fi
done
exit 0
EOF
    chmod +x "$fx/bin/dpkg-query" "$fx/bin/sudo" "$fx/bin/apt-get"
    : >"$fx/apt.log"

    # shellcheck disable=SC2031
    local opt_path="${fx}/bin:${PATH}"
    local out=""
    out="$(
      PATH="$opt_path" RIGFORCE_DRY_RUN=0 \
        bash -euo pipefail -c '
          source lib/common.sh
          source distros/kalighost.sh
          _kalighost_install_optional_packages thunar intel-media-va-driver libvulkan1
          printf "APPLIED=%s\n" "$APPLIED_COUNT"
        ' 2>&1
    )"
    [[ "$out" == *"retrying individually"* ]]
    [[ "$out" == *"Optional KaliGhost package 'intel-media-va-driver' unavailable"* ]]
    [[ "$out" == *"APPLIED=2"* ]]
    grep -Fxq "install -y thunar" "$fx/apt.log"
    grep -Fxq "install -y libvulkan1" "$fx/apt.log"
  )
}

check_sticky_banner_unit() {
  (
    set -euo pipefail
    # shellcheck source=lib/common.sh
    source lib/common.sh
    # shellcheck source=lib/ui.sh
    source lib/ui.sh

    # Non-TTY init must not pin or emit DECSTBM escape sequences
    local out
    out="$(ui_banner_init "Unit Test")"
    [[ "$out" == *"Unit Test"* && "$out" != *$'\033['*r* ]]

    # Simulated pinned state: verify auto-clear triggers right before scrolling
    _UI_PINNED=1
    _UI_BODY_TOP=17
    _UI_BODY_HEIGHT=5
    _UI_BODY_LINE=0

    ui_before_output 1
    [[ "$_UI_BODY_LINE" -eq 1 ]]
    ui_before_output 2
    [[ "$_UI_BODY_LINE" -eq 3 ]]
    ui_before_output 1
    [[ "$_UI_BODY_LINE" -eq 4 ]]
    # Next line would reach _UI_BODY_HEIGHT (5) -> triggers ui_clear_body and resets to 1
    ui_before_output 1
    [[ "$_UI_BODY_LINE" -eq 1 ]]

    ui_banner_teardown
    [[ "$_UI_PINNED" -eq 0 ]]
  )
}

main() {
  cd -- "$ROOT_DIR"

  local -a bash_scripts=(
    rigforce.sh
    tests/verify.sh
    lib/*.sh
    distros/*.sh
    hypervisors/*.sh
    configs/polybar/launch.sh
    configs/rofi/bin/launcher
    configs/rofi/bin/powermenu
    configs/rofi/bin/runner
    configs/rofi/bin/screenshot
  )

  local -a sh_scripts=(
    configs/bspwm/bspwmrc
    configs/bspwm/scripts/ethernet_status.sh
    configs/bspwm/scripts/target_to_hack.sh
    configs/bspwm/scripts/vpn_status.sh
  )

  local -a zsh_scripts=(
    configs/shell/.zshrc
    configs/shell/.p10k.zsh
  )

  printf '=== 1. Syntax checks ===\n'
  local s
  for s in "${bash_scripts[@]}"; do
    run_check "bash -n ${s}" bash -n "$s"
  done
  for s in "${sh_scripts[@]}"; do
    run_check "sh -n ${s}" sh -n "$s"
  done
  if command -v zsh >/dev/null 2>&1; then
    for s in "${zsh_scripts[@]}"; do
      run_check "zsh -n ${s}" zsh -n "$s"
    done
  else
    printf '[SKIP] zsh not installed; skipping zsh -n\n'
  fi

  printf '\n=== 2. Static analysis (shellcheck) ===\n'
  if command -v shellcheck >/dev/null 2>&1; then
    run_check "shellcheck -s bash -x (RigForce + bash configs)" \
      shellcheck -s bash -x "${bash_scripts[@]}"
    run_check "shellcheck -s sh (POSIX configs)" \
      shellcheck -s sh "${sh_scripts[@]}"
  else
    fail "shellcheck is not installed"
  fi

  printf '\n=== 3. Structural & regression checks ===\n'
  run_check "No legacy postInstall.sh or duplicate shell dirs" check_no_legacy_duplicates
  run_check "No super + p collision in sxhkdrc" check_sxhkd_super_p
  run_check "Burp Suite uses PATH (burpsuite) in sxhkdrc" check_sxhkd_burp
  run_check "powermenu has no mpc or undefined DIR" check_powermenu_clean
  run_check "polybar config enables screenchange-reload and has no font-3" check_polybar_config
  run_check "polybar modules.ini uses 6 workspaces and 24h time without %p" check_polybar_modules
  run_check "No QT_STYLE_OVERRIDE=kvantum in RigForce" check_no_kvantum_override
  run_check "Visual profile configs preserved (arch, kali, kalighost)" check_visual_profiles
  run_check "configs/polybar/.gitkeep is non-executable (0644)" check_gitkeep_mode

  printf '\n=== 4. CLI --help & --dry-run matrix ===\n'
  run_check "./rigforce.sh --help" bash -c './rigforce.sh --help >/dev/null'

  local pair distro hv
  for pair in "arch:kvm" "kali:vmware" "kalighost:bare" "arch:virtualbox"; do
    distro="${pair%%:*}"
    hv="${pair##*:}"
    run_check "./rigforce.sh --distro ${distro} --hypervisor ${hv} --dry-run (with summary)" \
      bash -c "./rigforce.sh --distro '${distro}' --hypervisor '${hv}' --dry-run | grep -q 'dry-run summary'"
  done

  run_check "kalighost skips hypervisor selection & enforces bare (CLI + interactive)" \
    check_kalighost_skips_hypervisor
  run_check "kalighost dry-run includes nvim, kitty, Orchis/Papirus GTK, shell & omits WM stack" \
    check_kalighost_full_profile_dry_run
  run_check "kalighost dry-run (default & --allow-root, unset USER) has full shell parity with kali" \
    check_kalighost_shell_parity_dry_run

  run_check "Reject invalid --distro" \
    bash -c '! ./rigforce.sh --distro invalid --hypervisor kvm --dry-run >/dev/null 2>&1'

  printf '\n=== 5. Unit & strict-idempotency checks ===\n'
  run_check "make_tmpdir cleanup & install_dir_clean idempotency" check_common_unit
  run_check "detect_distro & detect_hypervisor matrix" check_detect_unit
  run_check "ensure_file_synced (apply -> skip 0 rewrites -> update)" check_ensure_file_synced_unit
  run_check "ensure_dir_synced (apply -> skip 0 rewrites -> update)" check_ensure_dir_synced_unit
  run_check "ensure_line_in_file (apply -> skip, no duplicates)" check_ensure_line_in_file_unit
  run_check "ensure_packages mock (pacman + dpkg-query filtering & skip)" check_ensure_packages_mock_unit
  run_check "Second-pass strict idempotency ([SKIP] & 0 rewrites)" check_second_pass_zero_rewrites
  run_check "Sticky banner (non-TTY safe + auto-clear before scroll + teardown)" check_sticky_banner_unit
  run_check "Target user/home resolution (unset USER, sudo --allow-root, native root)" check_target_identity_unit
  run_check "KaliGhost optional GUI/GPU pkg failure propagates and retries individually" check_kalighost_optional_pkg_fallback_unit

  printf '\nSummary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
  [[ "$FAIL_COUNT" -eq 0 ]]
}

main "$@"
