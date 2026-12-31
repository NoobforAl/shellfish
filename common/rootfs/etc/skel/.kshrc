# ~/.kshrc - interactive ksh settings

set -o emacs                       # arrow keys, Ctrl-A/E, Ctrl-R history search
HISTFILE=$HOME/.ksh_history
HISTSIZE=5000
HISTCONTROL=ignoredups:ignorespace

if [ "$(id -u)" -eq 0 ]; then
	PS1='\[\e[1;31m\]\u@\h\[\e[0m\]:\w# '
else
	PS1='\[\e[1;32m\]\u@\h\[\e[0m\]:\w\$ '
fi

alias ll='ls -lh'
alias la='ls -lAh'
alias ..='cd ..'
alias df='df -h'
alias du='du -h'
alias listening='netstat -an | grep LISTEN'
alias fwrules='doas pfctl -sr'
alias update='distro-update'
alias sysinfo='hwcheck system'
