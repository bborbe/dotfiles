# Start zsh for interactive login shells (POSIX sh).
if [ -n "${BASH_VERSION:-}" ]; then
	: # .bash_profile owns the hand-off for bash
elif [ -t 0 ] && [ -t 1 ] && SHELL=$(command -v zsh); then
	export SHELL
	exec "$SHELL"
fi

# Added by LM Studio CLI (lms)
export PATH="$PATH:$HOME/.lmstudio/bin"
# End of LM Studio CLI section

# Hermes Agent — ensure ~/.local/bin is on PATH
export PATH="$HOME/.local/bin:$PATH"
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
