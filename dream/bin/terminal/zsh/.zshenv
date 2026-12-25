# Dream: how a terminal starts. zsh reads this first, then your own files, which stay
# as they are.
# 1. A new window still changes its size when the first prompt comes. The mark zsh puts
#    before a prompt ("%", for output that ended without a new line) then stayed behind,
#    with an empty line after it. Nothing has been printed yet, so the first prompt goes
#    without the mark.
# 2. Without the big picture of the system (terminal.picture). Your ~/.zshrc prints it
#    unless there is a "pokego", so until the first prompt there is one that says nothing.

if [[ ${DREAM_ZDOTDIR:-} == /* ]]; then export ZDOTDIR=$DREAM_ZDOTDIR; else unset ZDOTDIR; fi
unset DREAM_ZDOTDIR

if [[ -o interactive ]]; then
	unsetopt prompt_sp
	[[ ${DREAM_PICTURE:-} == true ]] || pokego() { : }
	_dream_ready() {
		setopt prompt_sp
		[[ ${DREAM_PICTURE:-} == true ]] || unfunction pokego 2> /dev/null
		unset DREAM_PICTURE
		unfunction _dream_ready 2> /dev/null
		precmd_functions=(${precmd_functions:#_dream_ready})
	}
	typeset -ga precmd_functions
	precmd_functions+=(_dream_ready)
fi

[[ -r ${ZDOTDIR:-$HOME}/.zshenv ]] && source "${ZDOTDIR:-$HOME}/.zshenv"
