
# Start zsh for interactive login shells. Bash reads .bash_profile before
# .profile, so without this the .profile hand-off never runs.
if [[ $- == *i* && -z ${BASH_EXECUTION_STRING:-} ]] && SHELL=$(command -v zsh); then
	export SHELL
	exec "$SHELL"
fi

# The next line updates PATH for the Google Cloud SDK.
if [ -f "$HOME/google-cloud-sdk/path.bash.inc" ]; then . "$HOME/google-cloud-sdk/path.bash.inc"; fi

# The next line enables shell command completion for gcloud.
if [ -f "$HOME/google-cloud-sdk/completion.bash.inc" ]; then . "$HOME/google-cloud-sdk/completion.bash.inc"; fi

# Claude Code + Hermes — ~/.local/bin on PATH for `bash -lc` launches (wezterm tabs)
export PATH="$HOME/.local/bin:$PATH"
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
