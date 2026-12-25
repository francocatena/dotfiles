#!/bin/sh
# Tests for the jump mode of .tmux.conf (prefix-t and a colour), its keys
# pressed for real: what is typed after a jump is for the window

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

start_tmux 200

windows() {
  tmux_ new-window -t :99 'sleep 600'
  tmux_ kill-window -a -t :99
  tmux_ rename-window "$1"
  tmux_ move-window -r
  shift

  for name; do tmux_ new-window -d -n "$name" 'sleep 600'; done
}
current() { tmux_ display-message -p '#{window_index}'; }
screen() { tmux_ capture-pane -p | tr -d '\n '; }
table() { tmux_ list-clients -f '#{!=:#{client_termname},}' -F '#{client_key_table}' | tr '\n' ' '; }
ready() { expect_soon 'root root ' "ready, $1" table; }

# In windows that show what they get
kinds() {
  windows here "$@"
  window=2
  for kind; do
    tmux_ respawn-pane -k -t ":$window" 'stty -echo -icanon -icrnl; exec cat -v'
    case $kind in
      flagged) tmux_ set-option -w -t ":$window" @flagged 1 ;;
      shell) tmux_ set-option -p -t ":$window" @shell working ;;
      *) tmux_ set-option -w -t ":$window" @agent "$kind" ;;
    esac
    window=$((window + 1))
  done
  sleep 0.5
}

windows here
start_terminal 1

kinds blocked "done" working background shell flagged
window=2
for key in r y g c b f; do
  for press in "$key" "$(printf %s "$key" | tr '[:lower:]' '[:upper:]')"; do
    tmux_ select-window -t :1
    # Looking at them took these marks away
    tmux_ set-option -w -t :2 @agent blocked
    tmux_ set-option -w -t :3 @agent 'done'
    tmux_ set-option -p -t :6 @shell working
    press C-a t "$press"
    expect_soon "$window" "$press jumps" current
    press Enter
    expect_soon '^M' "Enter after $press is typed" screen
    ready "after $press"
    tmux_ send-keys -R
  done
  window=$((window + 1))
done

# Whatever comes first
kinds blocked
for pair in 1:1 x:x Space: Escape:'^[' Up:'^[[A' n:n; do
  tmux_ select-window -t :1
  tmux_ set-option -w -t :2 @agent blocked
  press C-a t r
  expect_soon 2 "a jump before ${pair%%:*}" current
  press "${pair%%:*}" .
  expect_soon "${pair#*:}." "${pair%%:*} is typed" screen
  tmux_ send-keys -R
done

kinds working working working
press C-a t
expect_soon 1 'the bar tells it waits for a colour' on_screen JUMP
press g g g
expect_soon 4 'jumps in a row' current
press G
expect_soon 3 'and back' current
ready 'after a pause'
press C-a t g
expect_soon 4 'and once more' current
expect_soon 0 'the jump mode ends by itself' on_screen JUMP
press g
expect_soon g 'the letters are typed again' screen
expect_text 4 "$(current)" 'and jump no more'

# The tab you arrive at is shown inverted, for a moment
inverted() { terminal capture-pane -p -e | tail -n 1 | grep -o '48;2;253;246;227m[^●]*● [^●]*' | sed 's/.\[[0-9;]*m//g' | grep -o '[0-9] [a-z]*' | head -n 1 | tr '\n' ' '; }
expect_soon '' 'no tab stands out' inverted
press C-a 2
expect_soon '2 working ' 'the tab arrived at stands out' inverted
press C-a 4
expect_soon '4 working ' 'only the last one' inverted
expect_soon '' 'for a moment' inverted

press C-a t r
expect_soon 4 'none of the kind: it stays' current
press Enter
expect_soon 'g^M' 'and Enter is typed' screen

press C-a t x
ready 'after a key that is no colour'
press z
expect_soon 'g^Mz' 'which is not typed' screen

report
