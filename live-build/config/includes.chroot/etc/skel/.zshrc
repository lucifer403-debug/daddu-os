# Daddu OS Zsh Configuration — Cyber/Hacker Neon + Clean macOS feel

export EDITOR="nvim"
export VISUAL="nvim"
export PAGER="less"
export QT_QPA_PLATFORMTHEME="qt5ct"
export PATH="$HOME/.local/bin:/usr/local/bin:$PATH"

# History
HISTFILE="$HOME/.zsh_history"
HISTSIZE=10000
SAVEHIST=10000
setopt HIST_IGNORE_DUPS HIST_IGNORE_SPACE SHARE_HISTORY APPEND_HISTORY AUTO_CD

# Completion
autoload -Uz compinit && compinit -d "$HOME/.zcompdump"
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"

# Plugins (safe conditional load)
[ -f /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ] && \
    source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
[ -f /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ] && \
    source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

# Prompt: Starship if installed, else built-in Neon cyan/magenta prompt
if command -v starship >/dev/null 2>&1; then
    eval "$(starship init zsh)"
else
    PROMPT='%F{cyan}╭─%f%F{magenta}%n%f%F{242}@%f%F{cyan}%m%f %F{white}%~%f
%F{cyan}╰─❯%f '
    RPROMPT='%F{242}%D{%H:%M}%f'
fi

# Aliases — productivity & security
alias ls='ls --color=auto'
alias ll='ls -lah --color=auto'
alias la='ls -A --color=auto'
alias grep='grep --color=auto'
alias myip='curl -s https://ifconfig.me; echo'
alias ports='ss -tulpn'
alias mem='free -h'
alias temp='sensors 2>/dev/null || cat /sys/class/thermal/thermal_zone0/temp'
alias serve='python3 -m http.server 8000'
alias studio='neon-studio'
alias tools='neon-tools'

# Security quick aliases
alias nmap-fast='nmap -sC -sV -T4'
alias nmap-full='nmap -p- -sC -sV -T4'

# Optional lightweight greeting on interactive shell
if [[ -o interactive ]] && [ -z "${NEON_NO_BANNER:-}" ]; then
    if command -v fastfetch >/dev/null 2>&1; then
        fastfetch --logo small 2>/dev/null || true
    elif command -v neofetch >/dev/null 2>&1; then
        neofetch --ascii_distro kali --disable packages 2>/dev/null || true
    fi
fi
