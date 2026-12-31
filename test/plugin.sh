#!/bin/sh
# Tests for the fcatena oh-my-zsh plugin: its commands, and the marks its
# shells leave on tmux panes

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

plugin=$root/.oh-my-zsh/custom/plugins/fcatena/fcatena.plugin.zsh

mkdir -p "$home/.terminal/dircolors-solarized" "$home/git/shop" "$home/.claude"
: > "$home/.terminal/dircolors-solarized/dircolors.256dark"

# What oh-my-zsh brings, and on macOS coreutils
printf 'compdef() { }\nPS1="> "\nsource %s\n' "$plugin" > "$home/.zshrc"
stub gls < /dev/null
stub gdircolors < /dev/null

# zsh_ COMMANDS: with the plugin loaded
zsh_() { TERM=xterm-256color zsh -f -c "source ~/.zshrc; $1" 2>&1; }

expect_text '' "$(zsh_ '')" 'loads without a word'

# .zshrc, with what matters of oh-my-zsh stood in for

mkdir "$home/.oh-my-zsh"
cat > "$home/.oh-my-zsh/oh-my-zsh.sh" <<'ZSH'
alias bubu='bu && bup' bu='bundle update'
print -r -- $plugins > ~/plugins
ZSH
expect_text "bubu='brew update && brew upgrade'" "$(zsh -f -c "source $root/.zshrc; alias bubu" 2>&1)" 'bubu is for Homebrew'
expect_text "$([ "$(uname)" = Linux ] && echo 1 || echo 0)" "$(grep -c -w ssh-agent "$home/plugins")" 'ssh-agent only on Linux'

expect_text "$home/git/shop" "$(zsh_ 'c shop; pwd')" 'c'
expect_text "$home/git" "$(zsh_ 'c; pwd')" 'c, without a project'

echo text > "$home/a file"
zsh_ 'cd; bak "a file"'
expect_text text "$(cat "$home/a file.bak")" 'bak'
expect_text "$home/git" "$(zsh_ 'unalias ls 2> /dev/null; lcd ~/git > /dev/null; pwd')" 'lcd'

# shellcheck disable=SC2016
expect_match '*/.dotfiles/bin/git-safe "$@"*' "$(zsh_ 'functions __git_prompt_git')" 'the prompt uses git-safe'

# Claude Code on Z.ai

# shellcheck disable=SC2016
stub claude <<'SH'
echo "$ANTHROPIC_BASE_URL $ANTHROPIC_AUTH_TOKEN $*"
SH

expect_match '*needs ZAI_API_KEY*' "$(zsh_ claude-zai)" 'claude-zai without a key'
# shellcheck disable=SC2016
expect_text 1 "$(zsh_ 'claude-zai 2> /dev/null; echo $?')" 'which fails'
expect_text 'https://api.z.ai/api/anthropic test-key --resume' \
  "$(ZAI_API_KEY=test-key zsh_ 'claude-zai --resume')" 'claude-zai'
echo '{"Explore": {}}' > "$home/.claude/zai-agents.json"
expect_text 'https://api.z.ai/api/anthropic test-key --agents {"Explore": {}} -p hi' \
  "$(ZAI_API_KEY=test-key zsh_ 'claude-zai -p hi')" 'claude-zai with its agents'
# shellcheck disable=SC2016
expect_text 'mine, ' "$(ZAI_API_KEY=test-key zsh_ 'agents=mine; claude-zai > /dev/null; echo "$agents, $ANTHROPIC_BASE_URL"')" \
  'claude-zai leaves nothing behind'

# Marks: a shell in window 2, you in window 1

# Programs you sit in, which tell when they start
printf 'touch ~/started\nsleep 1\n' | tee "$home/stubs/vim" > "$home/stubs/claude"
chmod +x "$home/stubs/vim" "$home/stubs/claude"

start_tmux
tmux_ new-window -d -t :2 -e ZDOTDIR="$home" 'zsh -d'
mark() { tmux_ display-message -p -t :2 "#{@shell}"; }
type_() { tmux_ send-keys -t :2 "$1" Enter; }
ready() { tmux_ capture-pane -p -t :2 | grep -c '^>'; }
expect_soon 1 'the shell starts' ready

type_ 'sleep 1'; expect_soon working 'a command runs' mark
expect_soon "done" 'and finishes, unseen' mark
tmux_ select-window -t :2; expect_soon '' 'then seen' mark
type_ 'sleep 1'; expect_soon working 'a command runs while you look' mark
expect_soon '' 'and finishes' mark

# Programs you sit in: a mark would be there before they start
tmux_ select-window -t :1
started() { [ -e "$home/started" ] && rm "$home/started" && echo yes; }

for command in vim 'EDITOR=x vim' zshconfig claude 'ZAI_API_KEY=x claude-zai'; do
  type_ "$command"
  expect_soon yes "$command starts" started
  expect_text '' "$(mark)" "$command is not marked"
  sleep 1.3
done

# A killed agent leaves its mark behind, until the prompt is back
agent() { tmux_ display-message -p -t :2 "#{@agent}"; }
# shellcheck disable=SC2016
printf '"$HOME"/.tmux/agent-attention.sh blocked\nsleep 1\nkill -9 $$\n' > "$home/stubs/claude"
type_ claude
expect_soon blocked 'claude asks' agent
expect_soon '' 'killed, its mark goes' agent
tmux_ set-option -w -t :2 @agent blocked
type_ 'sleep 0.1'
sleep 1; expect_text blocked "$(agent)" 'after other commands the mark is left alone'

report
