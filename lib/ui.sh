#!/usr/bin/env bash
# RigForce — Terminal UI (Ayu Dark crown banner & interactive cursor selector)

if [[ -n "${_RIGFORCE_UI_LOADED:-}" ]]; then
  return 0
fi
readonly _RIGFORCE_UI_LOADED=1

# Ayu Dark ANSI palette
if [[ -t 1 ]]; then
  if [[ "${COLORTERM:-}" == "truecolor" || "${COLORTERM:-}" == "24bit" ]]; then
    _UI_RESET=$'\033[0m'
    _UI_BOLD=$'\033[1m'
    _UI_GOLD=$'\033[38;2;255;180;84m'     # #FFB454 — Crown / Accent
    _UI_ORANGE=$'\033[38;2;255;143;64m'   # #FF8F40 — Secondary accent
    _UI_CYAN=$'\033[38;2;57;186;230m'     # #39BAE6 — Titles / Highlights
    _UI_GREEN=$'\033[38;2;170;217;76m'    # #AAD94C — Active selection
    _UI_FG=$'\033[38;2;191;189;182m'      # #BFBDB6 — Foreground
    _UI_MUTED=$'\033[38;2;99;106;114m'    # #636A72 — Hints / Borders
  else
    _UI_RESET=$'\033[0m'
    _UI_BOLD=$'\033[1m'
    _UI_GOLD=$'\033[1;33m'
    _UI_ORANGE=$'\033[0;33m'
    _UI_CYAN=$'\033[0;36m'
    _UI_GREEN=$'\033[1;32m'
    _UI_FG=$'\033[0;37m'
    _UI_MUTED=$'\033[0;90m'
  fi
else
  _UI_RESET=""
  _UI_BOLD=""
  _UI_GOLD=""
  _UI_ORANGE=""
  _UI_CYAN=""
  _UI_GREEN=""
  _UI_FG=""
  _UI_MUTED=""
fi

ui_banner() {
  local subtitle="${1:-Modular Pentest & Desktop Environment}"

  printf '\n'
  printf '%s%s' "${_UI_BOLD}" "${_UI_GOLD}"
  cat <<'EOF'
          /\         /\         /\
         /  \       /  \       /  \
        /    \_____/    \_____/    \
        \  o    *    /\    *    o  /
         \________________________/
          [======================]
EOF
  printf '%s' "${_UI_CYAN}"
  cat <<'EOF'
     ____  _       ______
    / __ \(_)___ _/ ____/___  _____________
   / /_/ / / __ `/ /_  / __ \/ ___/ ___/ _ \
  / _, _/ / /_/ / __/ / /_/ / /  / /__/  __/
 /_/ |_/_/\__, /_/    \____/_/   \___/\___/
         /____/
EOF
  printf '%s' "${_UI_RESET}"
  printf '  %s%s%s\n' "${_UI_MUTED}" "────────────────────────────────────────────" "${_UI_RESET}"
  printf '  %s%s%s\n\n' "${_UI_ORANGE}" "${subtitle}" "${_UI_RESET}"
}

_ui_cursor_hide() {
  if [[ -t 1 ]] && command -v tput >/dev/null 2>&1; then
    tput civis 2>/dev/null || true
  fi
}

_ui_cursor_show() {
  if [[ -t 1 ]] && command -v tput >/dev/null 2>&1; then
    tput cnorm 2>/dev/null || true
  fi
}

# Usage: ui_select <out_var> <prompt> <option1> [option2 ...]
# Interactive arrow-key (and j/k) selector. Falls back to numbered input when non-TTY.
# Returns 0 on selection (assigns chosen string to <out_var>), 130 on cancel (q/Esc).
ui_select() {
  local _ui_out_var="${1:-}"
  local _ui_prompt="${2:-Select an option}"
  shift 2 || {
    printf 'ui_select: usage: ui_select <out_var> <prompt> <opt1> [opt2 ...]\n' >&2
    return 1
  }

  if [[ -z "$_ui_out_var" || ! "$_ui_out_var" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
    printf 'ui_select: invalid output variable name: %s\n' "$_ui_out_var" >&2
    return 1
  fi

  local _ui_options=("$@")
  local _ui_count="${#_ui_options[@]}"
  if [[ "$_ui_count" -eq 0 ]]; then
    printf 'ui_select: at least one option is required\n' >&2
    return 1
  fi

  # Non-interactive TTY fallback (numbered menu)
  if [[ ! -t 0 || ! -t 1 ]]; then
    local _ui_i _ui_choice
    printf '%s\n' "$_ui_prompt" >&2
    for ((_ui_i = 0; _ui_i < _ui_count; _ui_i++)); do
      printf '  %d) %s\n' "$((_ui_i + 1))" "${_ui_options[$_ui_i]}" >&2
    done
    printf 'Choice [1-%d]: ' "$_ui_count" >&2
    if ! IFS= read -r _ui_choice; then
      return 1
    fi
    if [[ "$_ui_choice" =~ ^[0-9]+$ ]] && ((_ui_choice >= 1 && _ui_choice <= _ui_count)); then
      printf -v "$_ui_out_var" '%s' "${_ui_options[$((_ui_choice - 1))]}"
      return 0
    fi
    return 1
  fi

  local _ui_selected=0
  local _ui_key=""
  local _ui_rest=""
  local _ui_i

  printf '%s%s%s%s\n' "${_UI_BOLD}" "${_UI_CYAN}" "$_ui_prompt" "${_UI_RESET}"
  printf '%s  (↑/↓ or j/k to move, Enter to confirm, q/Esc to cancel)%s\n' "${_UI_MUTED}" "${_UI_RESET}"

  _ui_cursor_hide

  _ui_render_options() {
    for ((_ui_i = 0; _ui_i < _ui_count; _ui_i++)); do
      if [[ "$_ui_i" -eq "$_ui_selected" ]]; then
        printf '\033[2K  %s%s❯ %s%s\n' "${_UI_BOLD}" "${_UI_GREEN}" "${_ui_options[$_ui_i]}" "${_UI_RESET}"
      else
        printf '\033[2K    %s%s%s\n' "${_UI_FG}" "${_ui_options[$_ui_i]}" "${_UI_RESET}"
      fi
    done
  }

  _ui_render_options

  while true; do
    IFS= read -rsn1 _ui_key || {
      _ui_cursor_show
      return 130
    }

    case "$_ui_key" in
      $'\033')
        # Read optional escape sequence (arrow keys: [A / [B)
        IFS= read -rsn2 -t 0.05 _ui_rest || _ui_rest=""
        case "$_ui_rest" in
          "[A")
            _ui_selected=$(((_ui_selected - 1 + _ui_count) % _ui_count))
            ;;
          "[B")
            _ui_selected=$(((_ui_selected + 1) % _ui_count))
            ;;
          "")
            _ui_cursor_show
            return 130
            ;;
        esac
        ;;
      k | K)
        _ui_selected=$(((_ui_selected - 1 + _ui_count) % _ui_count))
        ;;
      j | J)
        _ui_selected=$(((_ui_selected + 1) % _ui_count))
        ;;
      q | Q)
        _ui_cursor_show
        return 130
        ;;
      "")
        _ui_cursor_show
        printf -v "$_ui_out_var" '%s' "${_ui_options[$_ui_selected]}"
        return 0
        ;;
    esac

    # Move cursor back up $_ui_count lines and redraw
    printf '\033[%dA' "$_ui_count"
    _ui_render_options
  done
}
