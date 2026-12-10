# Use c to access project's directory
c() { cd ~/git/$1; }
_c() { _files -W ~/git -/; }
compdef _c c

# Move a file to a .bak
bak() { mv -- "$1" "$1.bak"; }

# CD and then list
lcd() { cd -- "${1:-$HOME}" && ls; }

# Claude Code on Z.ai, sharing sessions with plain claude. GLM-5.4 for the main
# conversation, GLM-5.3-Flash for Explore and agents that declare no model: the
# built-in Explore ignores CLAUDE_CODE_SUBAGENT_MODEL, hence zai-agents.json.
# Unknown to Claude Code, these models compact only near 1M, past where Z.ai
# refuses, so the window is set here. Without a token, Claude Code sends the
# claude.ai login to ANTHROPIC_BASE_URL
claude-zai() {
  if [[ -z $ZAI_API_KEY ]]; then
    echo 'claude-zai: needs ZAI_API_KEY in ~/.env' >&2
    return 1
  fi

  agents=()
  [[ -r ~/.claude/zai-agents.json ]] && agents=(--agents "$(< ~/.claude/zai-agents.json)")

  ANTHROPIC_BASE_URL=https://api.z.ai/api/anthropic \
  ANTHROPIC_AUTH_TOKEN=$ZAI_API_KEY \
  ANTHROPIC_MODEL=opus \
  ANTHROPIC_DEFAULT_OPUS_MODEL='glm-5.4[1m]' \
  ANTHROPIC_DEFAULT_SONNET_MODEL='glm-5.4[1m]' \
  ANTHROPIC_DEFAULT_HAIKU_MODEL='glm-5.3-flash[1m]' \
  CLAUDE_CODE_SUBAGENT_MODEL=haiku \
  CLAUDE_CODE_AUTO_COMPACT_WINDOW=200000 \
  API_TIMEOUT_MS=3000000 \
    command claude "${agents[@]}" "$@"
}

# Aliases
alias dfu='~/.dotfiles/dotfiles update'
alias lh='ls -lh'
alias r='rails'
alias rtm='rake test:models'
alias rtc='rake test:controllers'
alias rti='rake test:integration'
alias y='yarn'
alias tmuxconfig='vim ~/.tmux.conf'
alias vimconfig='vim ~/.vim/vimrc'
alias zshconfig='vim ~/.zshrc'

# OS specific stuff
if [[ $(uname) == 'Linux' ]] ; then
  export EDITOR='vim'

  alias ccopy='xsel -b'
  alias cpaste='xsel -b -o'
elif [[ $(uname) == 'Darwin' ]]; then
  export GPG_TTY=$(tty)

  alias ccopy='pbcopy'
  alias cpaste='pbpaste'
  alias ls='gls --color=auto'
  alias dircolors='gdircolors'
fi

# Added slash when changing dirs
zstyle ':completion:*' special-dirs true

# Fix reverse search in tmux
bindkey "${terminfo[kcuu1]}" up-line-or-search
bindkey "${terminfo[kcud1]}" down-line-or-search

# Load zmv
autoload -U zmv

# Disable flow control commands (keeps C-s from freezing everything)
[[ -t 0 ]] && stty start undef stop undef

# Add solarized dircolors
eval `dircolors $HOME/.terminal/dircolors-solarized/dircolors.256dark`
