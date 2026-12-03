# SPDX-License-Identifier: GPL-3.0-or-later
# Klevix default zsh configuration, sourced from ~/.zshrc.

HISTFILE=~/.zsh_history
HISTSIZE=10000
SAVEHIST=10000
setopt append_history share_history hist_ignore_dups hist_ignore_space
setopt auto_cd interactive_comments no_beep

autoload -Uz compinit && compinit -d ~/.cache/zcompdump
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'

bindkey -e
bindkey '^[[H' beginning-of-line
bindkey '^[[F' end-of-line
bindkey '^[[3~' delete-char
bindkey '^[[1;5C' forward-word
bindkey '^[[1;5D' backward-word

autoload -Uz vcs_info
precmd() { vcs_info }
zstyle ':vcs_info:git:*' formats ' %F{244}(%b)%f'
setopt prompt_subst

# user@host in Spark Orange, the path, the git branch, then the prompt sign.
PROMPT='%B%F{208}%n@%m%f%b %F{252}%~%f${vcs_info_msg_0_} %(?.%F{208}.%F{203})%#%f '

alias ls='ls --color=auto'
alias ll='ls -lh'
alias la='ls -lAh'
alias grep='grep --color=auto'
