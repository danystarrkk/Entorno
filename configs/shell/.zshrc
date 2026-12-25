# RigForce — Unified Zsh configuration (user & root, Arch / Kali / KaliGhost)

# Exit immediately on non-interactive shells
[[ $- != *i* ]] && return

# Powerlevel10k instant prompt (must stay near the top of ~/.zshrc)
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

# Powerlevel10k theme
if [[ -r "${HOME}/powerlevel10k/powerlevel10k.zsh-theme" ]]; then
  source "${HOME}/powerlevel10k/powerlevel10k.zsh-theme"
fi

# Optional zsh-sudo plugin
if [[ -r /usr/share/zsh-sudo/sudo.plugin.zsh ]]; then
  source /usr/share/zsh-sudo/sudo.plugin.zsh
fi

# History
HISTFILE="${HOME}/.zsh_history"
HISTSIZE=10000
SAVEHIST=10000
setopt histignorealldups sharehistory

# Preserve existing PATH and append optional directories only if present
typeset -U path PATH
if [[ -d "${HOME}/.local/bin" ]]; then
  path+=("${HOME}/.local/bin")
fi
if [[ -d /usr/local/go/bin ]]; then
  path+=("/usr/local/go/bin")
fi
export PATH

# Modern completion system (24h cache + compiled .zwc bytecode)
autoload -Uz compinit
zcompdump="${ZDOTDIR:-$HOME}/.zcompdump"
() {
  setopt localoptions extendedglob
  local -a stale
  stale=( "${zcompdump}"(#qN.mh+24) )
  if [[ ! -f "$zcompdump" ]] || (( ${#stale} > 0 )); then
    compinit -d "$zcompdump"
  else
    compinit -C -d "$zcompdump"
  fi
}
if [[ -s "$zcompdump" && ( ! -s "${zcompdump}.zwc" || "$zcompdump" -nt "${zcompdump}.zwc" ) ]]; then
  zcompile -U "$zcompdump"
fi
unset zcompdump

# Colors (initialized BEFORE completion list-colors)
if (( $+commands[dircolors] )); then
  eval "$(dircolors -b)"
fi
export LS_COLORS="rs=0:di=34:ln=01;36:mh=00:pi=40;33:so=01;35:do=01;35:bd=40;33;01:cd=40;33;01:or=40;31;01:mi=00:su=37;41:sg=30;43:ca=30;41:tw=30;42:ow=34;42:st=37;44:ex=01;32:*.tar=01;31:*.tgz=31:*.arc=01;31:*.arj=01;31:*.taz=01;31:*.lha=01;31:*.lz4=01;31:*.lzh=01;31:*.lzma=01;31:*.tlz=01;31:*.txz=01;31:*.tzo=01;31:*.t7z=01;31:*.zip=01;31:*.z=01;31:*.dz=01;31:*.gz=31:*.lrz=01;31:*.lz=01;31:*.lzo=01;31:*.xz=01;31:*.zst=01;31:*.tzst=01;31:*.bz2=01;31:*.bz=01;31:*.tbz=01;31:*.tbz2=01;31:*.tz=01;31:*.deb=31:*.rpm=01;31:*.jar=01;31:*.war=01;31:*.ear=01;31:*.sar=01;31:*.rar=01;31:*.alz=01;31:*.ace=01;31:*.zoo=01;31:*.cpio=01;31:*.7z=01;31:*.rz=01;31:*.cab=01;31:*.wim=01;31:*.swm=01;31:*.dwm=01;31:*.esd=01;31:*.jpg=01;35:*.jpeg=01;35:*.mjpg=01;35:*.mjpeg=01;35:*.gif=01;35:*.bmp=01;35:*.pbm=01;35:*.pgm=01;35:*.ppm=01;35:*.tga=01;35:*.xbm=01;35:*.xpm=01;35:*.tif=01;35:*.tiff=01;35:*.png=01;35:*.svg=01;35:*.svgz=01;35:*.mng=01;35:*.pcx=01;35:*.mov=01;35:*.mpg=01;35:*.mpeg=01;35:*.m2v=01;35:*.mkv=01;35:*.webm=01;35:*.webp=01;35:*.ogm=01;35:*.mp4=01;35:*.m4v=01;35:*.mp4v=01;35:*.vob=01;35:*.qt=01;35:*.nuv=01;35:*.wmv=01;35:*.asf=01;35:*.rm=01;35:*.rmvb=01;35:*.flc=01;35:*.avi=01;35:*.fli=01;35:*.flv=01;35:*.gl=01;35:*.dl=01;35:*.xcf=01;35:*.xwd=01;35:*.yuv=01;35:*.cgm=01;35:*.emf=01;35:*.ogv=01;35:*.ogx=01;35:*.aac=00;36:*.au=00;36:*.flac=00;36:*.m4a=00;36:*.mid=00;36:*.midi=00;36:*.mka=00;36:*.mp3=00;36:*.mpc=00;36:*.ogg=00;36:*.ra=00;36:*.wav=00;36:*.oga=00;36:*.opus=00;36:*.spx=00;36:*.xspf=00;36:"

# Completion styling
zstyle ':completion:*' auto-description 'specify: %d'
zstyle ':completion:*' completer _expand _complete _correct _approximate
zstyle ':completion:*' format 'Completing %d'
zstyle ':completion:*' group-name ''
zstyle ':completion:*' menu select=long
zstyle ':completion:*:default' list-colors ${(s.:.)LS_COLORS}
zstyle ':completion:*' list-colors ''
zstyle ':completion:*' list-prompt %SAt %p: Hit TAB for more, or the character to insert%s
zstyle ':completion:*' matcher-list '' 'm:{a-z}={A-Z}' 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=* l:|=*'
zstyle ':completion:*' select-prompt %SScrolling active: current selection at %p%s
zstyle ':completion:*' use-compctl false
zstyle ':completion:*' verbose true
zstyle ':completion:*:*:kill:*:processes' list-colors '=(#b) #([0-9]#)*=0=01;31'
zstyle ':completion:*:kill:*' command 'ps -u $USER -o pid,%cpu,tty,cputime,cmd'

# Dynamic aliases (portable across Arch, Kali, and containers)
if (( $+commands[bat] )); then
  _rf_bat="bat"
elif (( $+commands[batcat] )); then
  _rf_bat="batcat"
  alias bat="batcat"
fi
if [[ -n "${_rf_bat:-}" ]]; then
  alias cat="${_rf_bat}"
  alias catn="${_rf_bat} --style=plain"
  alias catnp="${_rf_bat} --style=plain --paging=never"
fi
unset _rf_bat

if (( $+commands[lsd] )); then
  alias ll='lsd -lh --group-dirs=first'
  alias la='lsd -a --group-dirs=first'
  alias l='lsd --group-dirs=first'
  alias lla='lsd -lha --group-dirs=first'
  alias ls='lsd --group-dirs=first'
fi

alias grepc='grep --colour=always'

# Pentest helpers
mkhack() {
  mkdir -p -- nmap content exploits burp
  touch -- notas.md
}

extractPorts() {
  local scan_file="${1:-}"
  if [[ -z "$scan_file" || ! -r "$scan_file" ]]; then
    printf 'Usage: extractPorts <nmap-greppable-file>\n' >&2
    return 1
  fi

  local ports ip_address
  ports="$(command cat -- "$scan_file" | command grep -oP '\d{1,5}/open' | awk -F'/' '{print $1}' | xargs | tr ' ' ',')"
  ip_address="$(command cat -- "$scan_file" | command grep -oP '\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}' | sort -u | head -n 1)"

  printf '\n[*] Extracting information...\n\n'
  printf '\t[*] IP Address: %s\n' "${ip_address:-N/A}"
  printf '\t[*] Open ports: %s\n\n' "${ports:-none}"

  if [[ -n "$ports" ]] && (( $+commands[xclip] )) && [[ -n "${DISPLAY:-}" ]]; then
    printf '%s' "$ports" | xclip -sel clip
    printf '[*] Ports copied to clipboard\n\n'
  fi
}

settarget() {
  local ip_address="${1:-}"
  local machine_name="${2:-}"
  if [[ -z "$ip_address" ]]; then
    printf 'Usage: settarget <ip> [machine_name]\n' >&2
    return 1
  fi
  mkdir -p -- "${HOME}/.config/bin"
  printf '%s %s\n' "$ip_address" "$machine_name" >"${HOME}/.config/bin/target"
  if (( $+commands[polybar-msg] )); then
    polybar-msg action "#target_status.hook.0" >/dev/null 2>&1 || true
  fi
}

cleartarget() {
  mkdir -p -- "${HOME}/.config/bin"
  : >"${HOME}/.config/bin/target"
  if (( $+commands[polybar-msg] )); then
    polybar-msg action "#target_status.hook.0" >/dev/null 2>&1 || true
  fi
}

# Fix for Java GUI apps (BurpSuite, Ghidra) under Xwayland
alias xrun="env GDK_BACKEND=x11 _JAVA_AWT_WM_NONREPARENTING=1"

# Run GUI tools requiring an isolated D-Bus session (useful inside Docker containers)
sinDB() {
  if (( $# == 0 )); then
    printf '[!] Usage: sinDB <binary> [args...]\n' >&2
    return 1
  fi
  if ! (( $+commands[dbus-run-session] )); then
    printf '[!] dbus-run-session is not installed.\n' >&2
    return 1
  fi
  printf '[+] Running '\''%s'\'' in a private D-Bus session...\n' "$*"
  dbus-run-session "$@"
}

# Powerlevel10k & fzf
if [[ -r "${HOME}/.p10k.zsh" ]]; then
  source "${HOME}/.p10k.zsh"
fi
if [[ -r "${HOME}/.fzf.zsh" ]]; then
  source "${HOME}/.fzf.zsh"
fi

# Optional kalibox awtkick Swing repaint workaround (enabled only when jar exists)
if [[ -f "${HOME}/.local/share/awtkick/awtkick.jar" ]] && {
  [[ -z "${JAVA_TOOL_OPTIONS:-}" || "${JAVA_TOOL_OPTIONS}" != *awtkick* ]]
}; then
  export JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:+${JAVA_TOOL_OPTIONS} }-javaagent:${HOME}/.local/share/awtkick/awtkick.jar"
fi

# Load zsh-syntax-highlighting LAST (Arch & Debian/Kali paths)
for _rf_zsh_hl in \
  /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh \
  /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh; do
  if [[ -r "$_rf_zsh_hl" ]]; then
    source "$_rf_zsh_hl"
    break
  fi
done
unset _rf_zsh_hl
