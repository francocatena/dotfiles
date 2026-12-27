#!/bin/sh
# Tests for .tmux.conf and the scripts its keys run: flag-nav.sh,
# group-windows.sh and shell-seen.sh

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

start_tmux 200

current() { tmux_ display-message -p '#{window_index}'; }
names() { tmux_ list-windows -F '#{window_name}' | paste -s -d ' ' -; }

# windows NAME...: only these, you in the first
windows() {
  tmux_ new-window -t :99 'sleep 600'
  tmux_ kill-window -a -t :99
  tmux_ rename-window "$1"
  tmux_ move-window -r
  shift

  for name; do tmux_ new-window -d -n "$name" 'sleep 600'; done
}

# The configuration

expect_text '' "$(tmux_ source-file .tmux.conf 2>&1)" 'loads without errors'
hooks=$(tmux_ show-hooks -g)
tmux_ source-file .tmux.conf
expect_text "$hooks" "$(tmux_ show-hooks -g)" 'a reload does not add hooks twice'

# Every script the configuration runs is there
scripts=$(grep -o '/\.tmux/[a-z-]*\.sh' .tmux.conf | sort -u)
for file in $scripts; do
  file=${file#/}
  expect_text yes "$([ -x "$file" ] && echo yes)" "$file can be run"
done

# The pulses: each second has one shade, the same every four
for pulse in @pulse @pulse-background @pulse-shell @pulse-mate; do
  format=$(tmux_ show-options -gv "$pulse")
  second=0
  shades=

  while [ "$second" -lt 60 ]; do
    padded=$(printf %02d "$second")
    shade=$(tmux_ display-message -p "$(printf '%s' "$format" | sed "s/%S/$padded/g")")
    shades="$shades$((second % 4)) $shade
"
    second=$((second + 1))
  done

  expect_text 4 "$(printf '%s' "$shades" | sort -u | grep -c .)" "$pulse goes by the clock"
  expect_text 3 "$(printf '%s' "$shades" | cut -d ' ' -f 2 | sort -u | grep -c .)" "$pulse has three shades"
done

# A new split starts where the pane is, or where the OpenCode session is
directory() { tmux_ display-message -p '#{T:@start-directory}'; }
expect_text "$(tmux_ display-message -p '#{pane_current_path}')" "$(directory)" 'a split starts here'
tmux_ set-option -p @opencode_directory /elsewhere
expect_text "$(tmux_ display-message -p '#{pane_current_path}')" "$(directory)" 'OpenCode is gone'
tmux_ set-option -p -u @opencode_directory

# Jumping between windows

nav() { in_tmux .tmux/flag-nav.sh "$@"; }

windows one two three four five
tmux_ set-option -w -t :2 @flagged 1
tmux_ set-option -w -t :3 @agent working
tmux_ set-option -w -t :4 @agent working
tmux_ set-option -p -t :5 @shell working

nav next; expect_text 2 "$(current)" 'the next one that wants you'
nav next; expect_text 2 "$(current)" 'the only one'
nav next working; expect_text 3 "$(current)" 'the next one working'
nav next working; expect_text 4 "$(current)" 'and the next'
nav next working; expect_text 3 "$(current)" 'around the end'
nav prev working; expect_text 4 "$(current)" 'around the start'
nav prev flagged; expect_text 2 "$(current)" 'the previous flagged'
nav next shell; expect_text 5 "$(current)" 'a command running'
nav next blocked; expect_text 5 "$(current)" 'none of the kind'

tmux_ select-window -t :1
tmux_ set-option -w -t :4 @agent blocked
nav prev; expect_text 4 "$(current)" 'a blocked one wants you'

windows one two three four five
tmux_ set-option -w -t :2 @agent 'done'
tmux_ set-option -w -t :3 @flagged 1
tmux_ set-option -w -t :4 @agent blocked
tmux_ set-option -w -t :5 @agent blocked
nav next urgent; expect_text 4 "$(current)" 'a blocked one before one done'
nav next urgent; expect_text 5 "$(current)" 'then the other blocked'
nav next urgent; expect_text 4 "$(current)" 'and around: others done are not for you'
tmux_ set-option -w -u -t :5 @agent
nav next urgent; expect_text 4 "$(current)" 'and no more'
tmux_ set-option -w -u -t :4 @agent
tmux_ set-option -p -t :3 @mate 1
for state in '' working background 'done'; do
  tmux_ select-window -t :5
  tmux_ set-option -w -t :3 @agent "$state"
  nav next urgent; expect_text 3 "$(current)" "then Mate, ${state:-idle}"
  nav next urgent; expect_text 3 "$(current)" "unless you are there, ${state:-idle}"
done
tmux_ select-window -t :5
nav prev urgent; expect_text 3 "$(current)" 'the previous one is Mate too'
tmux_ split-window -t :3 'sleep 600'
tmux_ select-window -t :5
nav next urgent; expect_text 3 "$(current)" 'also with another pane active there'
tmux_ select-window -t :5
nav next mate; expect_text 3 "$(current)" 'and for the key of its own'
tmux_ kill-pane -t :3
# They stay blocked, as none is answered: each of them, then Mate, and again
tmux_ set-option -w -t :2 @agent blocked
tmux_ set-option -w -t :5 @agent blocked
tmux_ select-window -t :4
walk() { for _ in 1 2 3 4; do nav "$1" urgent; current; done | paste -s -d ' ' -; }
expect_text '2 5 3 2' "$(walk next)" 'every blocked one, then Mate'
tmux_ select-window -t :4
expect_text '5 2 3 5' "$(walk prev)" 'and backwards'
tmux_ set-option -w -t :3 @agent blocked
tmux_ select-window -t :4
expect_text '2 3 5 2' "$(walk next)" 'Mate, blocked, is one of them'
tmux_ set-option -w -u -t :2 @agent
tmux_ set-option -w -u -t :5 @agent
tmux_ select-window -t :4
nav next urgent
nav next mate; expect_text 3 "$(current)" 'to Mate, already there'
tmux_ select-window -t :1
nav next mate; expect_text 3 "$(current)" 'to Mate, whatever it does'
tmux_ move-window -s :3 -t :9
tmux_ select-window -t :1
nav next mate; expect_text 9 "$(current)" 'and wherever its tab is'
tmux_ move-window -s :9 -t :3
tmux_ set-option -p -u -t :3 @mate
tmux_ select-window -t :1
nav next mate; expect_text 1 "$(current)" 'without Mate it stays'

# The colour of each dot. Mate's is its own, unless it is blocked
colour() { tmux_ display-message -p -t :2 '#{E:@state-colour}'; }
violet() { case $(colour) in '#[fg=#2b476f]'|'#[fg=#4c5c99]'|'#[fg=#6c71c4]') echo yes ;; esac; }
windows one two
for pair in 'blocked:#[fg=#dc322f]' 'done:#[fg=#b58900]' ':#[fg=#586e75]'; do
  tmux_ set-option -w -t :2 @agent "${pair%%:*}"
  expect_text "${pair#*:}" "$(colour)" "the dot, ${pair%%:*}"
done
tmux_ set-option -w -t :2 @agent working
expect_text '' "$(violet)" 'the dot, working'
tmux_ set-option -p -t :2 @mate 1
expect_text yes "$(violet)" "Mate's dot, working"
tmux_ split-window -t :2 'sleep 600'
expect_text yes "$(violet)" 'and with another pane active'
for pair in 'blocked:#[fg=#dc322f]' 'done:#[fg=#6c71c4]' 'background:#[fg=#41558b]' ':#[fg=#41558b]'; do
  tmux_ set-option -w -t :2 @agent "${pair%%:*}"
  expect_text "${pair#*:}" "$(colour)" "Mate's dot, ${pair%%:*}"
  expect_text "${pair%%:*}" "$(tmux_ display-message -p -t :2 '#{E:@state}')" "its state is the usual one, ${pair%%:*}"
done
tmux_ set-option -p -t :2 @shell 'done'
expect_text '#[fg=#41558b]' "$(colour)" "a command done in Mate's window"

windows one two three four five
tmux_ set-option -w -t :1 @agent blocked
tmux_ set-option -w -t :2 @agent blocked
tmux_ select-window -t :3
nav prev urgent; expect_text 2 "$(current)" 'the previous blocked'

expect_match '*switch-client -T jump' "$(tmux_ list-keys -T prefix t)" 'prefix-t starts the jump mode'

# Each key of the jump mode goes to its kind
for pair in r:blocked y:done g:working c:background b:shell f:flagged n:urgent; do
  key=${pair%%:*}
  kind=${pair#*:}
  upper=$(printf %s "$key" | tr '[:lower:]' '[:upper:]')
  expect_match "*-r*flag-nav.sh next $kind*" "$(tmux_ list-keys -T jump "$key")" "jump mode, $key"
  expect_match "*-r*flag-nav.sh prev $kind*" "$(tmux_ list-keys -T jump "$upper")" "jump mode, $upper"
done

expect_match '*-r*flag-nav.sh next mate*' "$(tmux_ list-keys -T jump m)" 'jump mode, m'

# Bringing windows together

group() { in_tmux .tmux/group-windows.sh "$@"; }

windows log 'api two' web 'API one' 'my api'
group group test api
expect_text 'log api two API one my api web' "$(names)" 'grouped after the first match, by name'
expect_text '1 2 3 4 5' "$(tmux_ list-windows -F '#{window_index}' | paste -s -d ' ' -)" 'without gaps'

windows one 'a.b' two 'a.b c' axb
group group test 'a.b'; expect_text 'one a.b a.b c two axb' "$(names)" 'the text is no pattern'
group group test nothing; expect_text 'one a.b a.b c two axb' "$(names)" 'no match'
tmux_ set-option -g @group-query two; group group test
expect_text 'one a.b a.b c two axb' "$(names)" 'a single match, from the option'

windows log api web 'api db'
tmux_ select-window -t :4
group join test api
expect_text 'log api web' "$(names)" 'joined'
expect_text '2 2' "$(tmux_ display-message -p '#{window_index} #{window_panes}')" 'you follow your pane'

windows api api api
tmux_ split-window -d -t :3 'sleep 600'
group join test api
expect_text 'api 4' "$(names) $(tmux_ display-message -p '#{window_panes}')" 'every pane is joined'

# Shells' marks

windows one two
tmux_ split-window -d -t :2 'sleep 600'
marks() { tmux_ list-panes -t :2 -F '#{@shell}' | paste -s -d , -; }
tmux_ set-option -p -t :2.0 @shell working
tmux_ set-option -p -t :2.1 @shell "done"
in_tmux .tmux/shell-seen.sh :2; expect_text 'seen,' "$(marks)" 'both seen'
in_tmux .tmux/shell-seen.sh :2; expect_text 'seen,' "$(marks)" 'seen again'
tmux_ set-option -p -t :2.0 @shell working
tmux_ select-window -t :2; expect_soon 'seen,' 'by looking at the window' marks

report
