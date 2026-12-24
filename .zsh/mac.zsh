if [[ "$OSTYPE" == "darwin"* ]]; then
	defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true

  ssh-add -q --apple-load-keychain

	# Homebrew
	if [ -f '/opt/homebrew/bin/brew' ]; then
		eval "$(/opt/homebrew/bin/brew shellenv)"
	fi

	# Golang
	export GOPATH=$HOME/code/go
	export GO=$GOPATH
	export GOROOT=/opt/go
	export GODEBUG=gocachelimit=10000
	export GO_TEST_PARALLEL="$(sysctl -n hw.ncpu)"
	if type "launchctl" > /dev/null; then
		#launchctl setenv GOROOT /opt/go
		launchctl setenv GOPATH ~/code/go
	fi
	# GOBIN ($GOPATH/bin) is deliberately NOT prepended here. /opt/homebrew/bin must
	# win for every released tool; a GOBIN copy is the development path. ~/.zshrc
	# appends GOBIN at the end of PATH. Prepending it here is what let four stale
	# shadows beat their casks — see [[Go Apps Install on macOS]].
	export PATH=$GOROOT/bin:$PATH

	# Rust/Cargo
	export PATH=$HOME/.cargo/bin:$PATH

	# google-cloud-sdk (user-owned install in $HOME — no sudo needed for `gcloud components update`)
	# path.zsh.inc prepends bin/ itself; do NOT also export PATH manually or entries duplicate.

	# The next line updates PATH for the Google Cloud SDK.
	if [ -f "$HOME/google-cloud-sdk/path.zsh.inc" ]; then . "$HOME/google-cloud-sdk/path.zsh.inc"; fi

	# The next line enables shell command completion for gcloud.
	if [ -f "$HOME/google-cloud-sdk/completion.zsh.inc" ]; then . "$HOME/google-cloud-sdk/completion.zsh.inc"; fi

	# Use python 3.12 for gcloud sdk
	export CLOUDSDK_PYTHON=/opt/homebrew/bin/python3.12

	# Mono
	export PATH=$PATH:/Library/Frameworks/Mono.framework/Versions/Current/bin



	# Dotnet
	export PATH=$PATH:/usr/local/share/dotnet

	# Flutter
	export PATH=$PATH:$HOME/code/flutter/bin

	# Phantomjs
	export PATH=$PATH:/opt/phantomjs/bin

	# Chromedriver
	export PATH=$PATH:/opt/chromedriver/bin

	# Postgresql (Homebrew postgresql@15, keg-only)
	export PATH=$PATH:/opt/homebrew/opt/postgresql@15/bin

	# Vagrant
	export PATH=$PATH:/Applications/Vagrant/bin

	# (MySQL removed 2026-07-12 — no longer needed; was MacPorts mysql57)

	# Java
	if type "/usr/libexec/java_home" > /dev/null; then
		export JAVA_HOME=`/usr/libexec/java_home`
	fi

	# Emacs
	export PATH=$PATH:/Applications/Emacs.app/Contents/MacOS/bin

	# WezTerm
	export PATH=$PATH:/Applications/WezTerm.app/Contents/MacOS

	# PhantomJS
	export PATH=$PATH:/opt/phantomjs-2.1.1-macosx/bin
	export PHANTOMJS_PATH=$PATH:"/opt/phantomjs-2.1.1-macosx/bin/phantomjs"

	# Python
	#export PATH=$(pyenv root)/shims:$PATH
	export PYENV_ROOT="$HOME/.pyenv"
	export PATH="$PYENV_ROOT/bin:$PATH"    # if `pyenv` is not already on PATH
	eval "$(pyenv init --path)"
	eval "$(pyenv init -)"

	# Rancher Desktop
	# export PATH=/Users/bborbe/.rd/bin:$PATH
	# export DOCKER_HOST=unix:///Users/bborbe/.rd/docker.sock
	# zstyle ':completion:*:*:-command-:*:*' ignored-patterns 'kuberlr'

	# Docker socket — prefer OrbStack if running, else Docker Desktop
	if [ -S "$HOME/.orbstack/run/docker.sock" ]; then
		export DOCKER_HOST=unix://$HOME/.orbstack/run/docker.sock
	elif [ -S "$HOME/.docker/run/docker.sock" ]; then
		export DOCKER_HOST=unix://$HOME/.docker/run/docker.sock
	fi
	# export DOCKER_HOST=tcp://127.0.0.1:1111

	# VS Code
	alias code='open -a /Applications/Visual\ Studio\ Code.app $1'
	alias vscode='open -a /Applications/Visual\ Studio\ Code.app $1'

	# Alias for pssh
	alias parallel-ssh='pssh'

	# Sleep
	alias sleepnow='sudo /usr/bin/pmset sleepnow'

  export OCTOPUS_BASE=/Users/bborbe/code/sm-octopus

  alias ij='open -na "IntelliJ IDEA.app" --args "$@"'

  export PR_REVIEWER_GITHUB_TOKEN=$(security find-generic-password -a "pr-reviewer" -s "PR_REVIEWER_GITHUB_TOKEN" -w 2>/dev/null)
  export DARK_FACTORY_GITHUB_TOKEN=$(security find-generic-password -a "dark-factory" -s "DARK_FACTORY_GITHUB_TOKEN" -w 2>/dev/null)
  export DARK_FACTORY_CLAUDE_CONFIG_DIR=$HOME/.claude-yolo
  export BITBUCKET_TOKEN=$(security find-generic-password -a "pr-reviewer" -s "BITBUCKET_TOKEN" -w 2>/dev/null)
  export BITBUCKET_ADMIN_TOKEN=$(security find-generic-password -a "bitbucket-admin-token" -s "BITBUCKET_ADMIN_TOKEN" -w 2>/dev/null)
  export BITBUCKET_READ_TOKEN=$(security find-generic-password -a "bitbucket-read-token" -s "BITBUCKET_READ_TOKEN" -w 2>/dev/null)
  export BAMBOO_TOKEN=$(security find-generic-password -a "bamboo-token" -s "BAMBOO_TOKEN" -w 2>/dev/null)

  # vault-cli completion
  if type "vault-cli" > /dev/null; then
    source <(vault-cli completion zsh)
  fi
fi
