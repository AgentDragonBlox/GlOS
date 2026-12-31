# What GlOS Terminal adds to bash: a short prompt, plain words when something goes wrong, and marks that tell the window where the prompt is.
# Your own ~/.bashrc comes first and keeps its say.
[[ -f /etc/bash.bashrc ]] && . /etc/bash.bashrc
[[ -f ~/.bashrc ]] && . ~/.bashrc

shopt -s checkwinsize histappend
HISTCONTROL=${HISTCONTROL:-ignoreboth}
[[ ${HISTSIZE:-500} == 500 ]] && HISTSIZE=5000 HISTFILESIZE=10000

__glos_ps1=
[[ $PS1 == '[\u@\h \W]\$ ' || $PS1 == '\s-\v\$ ' ]] || __glos_ps1=$PS1
__glos_ask() {
	local e=$? LC_ALL=C dir= c i arrow=32
	history -a
	for ((i = 0; i < ${#PWD}; i++)); do
		c=${PWD:i:1}
		case $c in [a-zA-Z0-9/._~-]) dir+=$c ;; *) printf -v c '%%%02X' "'$c"; dir+=${c/FFFFFFFFFFFFFF/} ;; esac
	done
	printf '\e]133;D;%s\a\e]7;file://%s\a' "$e" "$dir"
	((e == 0 || e == 130)) || arrow=91
	if [[ $__glos_ps1 ]]; then PS1='\[\e]133;A\a\]'$__glos_ps1'\[\e]133;B\a\]'
	else PS1='\[\e]133;A\a\e[94m\]\W \[\e['$arrow'm\]❯\[\e[0m\] \[\e]133;B\a\]'; fi
}
PROMPT_COMMAND=(__glos_ask "${PROMPT_COMMAND[@]}")
PS0='\e]133;C\a'

unalias ls cd mkdir 2>/dev/null
ls() { # with pictures; the usual ls as soon as it is asked for anything special
	local a
	[[ -t 1 ]] || { command ls "$@"; return; }
	for a; do [[ $a == -* ]] && { command ls --color=auto "$@"; return; }; done
	glos -ls "$@"
}
cd() { builtin cd "$@" 2>/dev/null || { glos -cd "$@" >&2; return 1; }; }
mkdir() {
	command mkdir "$@" || return
	[[ ! -t 1 || $# != 1 || $1 == -* ]] || printf '\e[32mMade a folder called “%s”.\e[0m\n' "$1"
}
help() { if (($#)); then builtin help "$@"; else glos help; fi; }
command_not_found_handle() { glos -unknown "$1" >&2; return 127; }

__glos_hello() { # a new window opens with what this computer is and what is here, as if it had been asked
	local rows c PS1=
	read -r rows _ < <(stty size); stty -echo -isig # what is typed meanwhile waits for the prompt
	__glos_ask
	PS1=${PS1//'\[\e]133;B\a\]'/}
	for c in 'glos info' ls; do
		[[ $c != ls ]] || glos -fits $((rows - 11)) || continue
		printf '%s%s\n' "$(tr -d '\001\002' <<<"${PS1@P}")" "$c"
		$c
	done
	stty echo isig
}
[[ ! ${GLOS_HELLO:-} ]] || { unset GLOS_HELLO; __glos_hello; }
unset -f __glos_hello
