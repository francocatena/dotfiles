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

  local agents=()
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

# The prompt asks git about every directory you enter: keep what a repository
# configures from running
__git_prompt_git() { ~/.dotfiles/bin/git-safe "$@"; }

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

  # With what there is, down to the terminal's own over ssh
  alias ccopy='clipcopy'
  alias cpaste='clippaste'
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

# In tmux, show on the tab what its shells do, like the agents do: a pulsing
# blue dot while a command runs in any of its panes, a yellow one once a
# command finished while you were not looking. Programs you sit in, rather
# than wait for, are left out (the agents mark their tab themselves)
if [[ -n $TMUX_PANE ]]; then
  _tmux_activity_ignore=(claude claude-zai opencode vi vim nvim less more man ssh mosh tmux top htop btop fg)

  _tmux_activity_preexec() {
    # The third argument has aliases expanded: vimconfig is vim. Variables set
    # for the command come before it
    local words=(${(z)3})
    while [[ $words[1] == [A-Za-z_]*=* ]]; do shift words; done
    [[ $words[1] == (claude|claude-zai|opencode|fg) ]] && _tmux_activity_agent=1
    (( ${_tmux_activity_ignore[(Ie)$words[1]]} )) && return
    _tmux_activity_busy=1
    tmux set-option -p -t "$TMUX_PANE" @shell working 2> /dev/null
  }

  _tmux_activity_precmd() {
    # Back at the prompt: an agent that was killed could not clear its mark
    if (( ${+_tmux_activity_agent} )); then
      unset _tmux_activity_agent
      ~/.tmux/agent-attention.sh clear &> /dev/null
    fi

    (( ${+_tmux_activity_busy} )) || return
    unset _tmux_activity_busy
    tmux if-shell -F -t "$TMUX_PANE" '#{&&:#{window_active},#{session_attached}}' \
      "set-option -p -u -t $TMUX_PANE @shell" \
      "set-option -p -t $TMUX_PANE @shell done" 2> /dev/null
  }

  autoload -Uz add-zsh-hook
  add-zsh-hook preexec _tmux_activity_preexec
  add-zsh-hook precmd _tmux_activity_precmd
fi
