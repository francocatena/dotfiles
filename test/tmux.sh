#!/bin/sh
# Tests for what .tmux.conf sets with no script: finding a tab, commands that
# fail, copy mode, and a reload. As if from a terminal

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

start_tmux
tmux_ new-window -d -n shop 'sleep 600'
tmux_ new-window -d -n shipping 'sleep 600'
start_terminal 1

at() { tmux_ display-message -p '#{window_name}'; }
mode() { tmux_ display-message -p '#{pane_mode}'; }
dead() { tmux_ list-windows -F '#{?pane_dead,#{window_name},}' | grep . | paste -s -d , -; }
tabs() { tmux_ list-windows -F '#{window_name}' | tail -n +2 | paste -s -d , -; }
marks() { tmux_ show-options -wqv -t "$1" @agent; }

# A pane that dies and stays on screen takes its marks with it

tmux_ new-window -d -n agent 'sleep 1; exit 3'
tmux_ set-option -p -t :agent remain-on-exit on
tmux_ set-option -p -t :agent @shell working
tmux_ set-option -w -t :agent @agent working
tmux_ set-option -w -t :agent @agent-pane "$(tmux_ display-message -p -t :agent '#{pane_id}')"
expect_soon agent 'a dead pane' dead
expect_soon '' 'is no agent at work' tmux_ display-message -p -t :agent '#{E:@state}'
tmux_ kill-window -t :agent
expect_text shop,shipping "$(tabs)" 'and can be killed'

# A reload keeps what each tab has

tmux_ set-option -w -t :shop @agent blocked
tmux_ set-option -w -t :shop @flagged 1
tmux_ set-option -p -t :shipping @mate 1
everything() {
  for window in 1 2 3; do tmux_ show-options -w -t ":$window"; tmux_ show-options -p -t ":$window"; done
  tmux_ show-hooks -g
  tmux_ list-keys
}
everything > "$home/before"
expect_text '' "$(tmux_ source-file "$root/.tmux.conf" 2>&1)" 'a reload has no errors'
everything > "$home/after"
expect_text '' "$(diff "$home/before" "$home/after")" 'and changes nothing'

if [ -z "$(tmux_ display-message -p '#{switch-mode-match-style}')" ]; then
  echo "$(tmux -V) is older than 3.8: what is new in it is not tested"
  report
  exit
fi

# Finding a tab

# Without the tab bar
listed() { terminal capture-pane -p | sed '$d' | grep -cF -- "$1"; }
press C-a f
expect_soon switch-mode 'the finder' mode
expect_soon 1 'with the tabs' listed '● 3 shipping'
press s h i
expect_soon 0 'narrowed by typing' listed '● 1 '
press Enter
expect_soon shipping 'goes to it' at
press C-a f Escape
expect_soon '' 'Escape leaves' mode
expect_text shipping "$(at)" 'to where it was'

# Commands that fail

tmux_ new-window -d -n fails 'exit 3'
tmux_ new-window -d -n works true
tmux_ new-window -d -n 'a shell'
tmux_ send-keys -t ':a shell' 'false; exit' Enter
expect_soon shop,shipping,fails 'only the one that failed stays' tabs
expect_text fails "$(dead)" 'dead'
tmux_ select-window -t :fails
press x
expect_soon shop,shipping 'until a key' tabs
tmux_ split-window -d -t :shop 'exit 3'
expect_soon 0,1 'also in a split' eval "tmux_ list-panes -t :shop -F '#{pane_dead}' | paste -s -d , -"

# Copy mode, with a program that goes on writing

# shellcheck disable=SC2016 # for the shell in the tab
tmux_ new-window -n log 'i=100; while :; do i=$((i + 1)); echo "line $i"; sleep 0.02; done'
# Without the position that copy mode shows in a corner
screen() { terminal capture-pane -p | sed -n 's/^\(line [0-9]*\).*/\1/p' | "$@"; }
moves() { was=$(screen "$@"); sleep 1; [ "$was" = "$(screen "$@")" ] || echo moves; }
sleep 3
press C-a Escape
expect_soon copy-mode 'copy mode' mode
expect_text moves "$(moves tail -n 2)" 'at the bottom new lines come in'
press k 0 v e
expect_text '' "$(moves cat)" 'but not while selecting'
press y
expect_text line "$(tmux_ show-buffer)" 'which copies'
press C-u C-u
expect_text '' "$(moves head -n 5)" 'nor scrolled up'
first=$(screen head -n 1)
press H 0 v e e y
expect_text "$first" "$(tmux_ show-buffer)" 'where what is copied is what is seen'

report
