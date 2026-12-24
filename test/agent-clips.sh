#!/bin/sh
# Tests for .tmux/agent-clips.sh. The menu is used for real: the client runs
# within a second tmux, which stands in for the terminal and its clipboard

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

script=$root/.tmux/agent-clips.sh
terminal=$home/terminal

terminal() { tmux -S "$terminal" "$@"; }
trap 'terminal kill-server 2> /dev/null; cleanup' EXIT

start_tmux
tmux_ new-window -d -t :2 'sleep 600'
tmux_ split-window -d -t :2 'sleep 600'
tmux_ split-window -d -t :2 'sleep 600'
pane() { tmux_ list-panes -t :2 -F '#{pane_id}' | sed -n "$1p"; }
agent=$(pane 1)
other=$(pane 2)
shell=$(pane 3)

# save PANE [hook]: the message on stdin
save() { TMUX=$socket,1,0 TMUX_PANE=$1 "$script" save "${2:-}"; }
clip() { tmux_ show-buffer -b "clip-${1#%}-$2" 2> /dev/null; }
count() { tmux_ list-buffers -F '#{buffer_name}' | grep -c "^clip-${1#%}-"; }

# What is found in a message

save "$agent" <<'MD'
Done, see [the docs](https://example.com/a_(b)?c=d&e=%20#f), and **https://example.com/bold**.

```
Fix the thing
```

1. Then run:

   ```sh
   git add -A
     git status # $(date) `date` 'ñandú' "\n"

   cd
   ```

~~~~text
```
nested
```
~~~~

Use ```inline``` code, (https://example.com/end). Again: https://example.com/bold

```

```
MD
expect_text 'https://example.com/a_(b)?c=d&e=%20#f' "$(clip "$agent" 1)" 'a link with parentheses'
expect_text 'https://example.com/bold' "$(clip "$agent" 2)" 'a link in bold'
expect_text 'Fix the thing' "$(clip "$agent" 3)" 'a block'
# shellcheck disable=SC2016
expect_text 'git add -A
  git status # $(date) `date` '\''ñandú'\'' "\n"

cd' "$(clip "$agent" 4)" 'a block within a list'
expect_text '```
nested
```' "$(clip "$agent" 5)" 'a block within a block'
expect_text 'https://example.com/end' "$(clip "$agent" 6)" 'a link at the end of a sentence'
expect_text 6 "$(count "$agent")" 'no repeated nor empty ones'

# One list for each pane

# shellcheck disable=SC2016
printf '```\nother\n```\n' | save "$other"
expect_text 'other 1 6' "$(clip "$other" 1) $(count "$other") $(count "$agent")" 'agents apart'

echo 'You are welcome.' | save "$agent"
expect_text 6 "$(count "$agent")" 'a message with nothing leaves the earlier ones'

# shellcheck disable=SC2016
printf '```\nnew\n```\n```\nunfinished\n' | save "$agent"
expect_text 'new unfinished 2' "$(clip "$agent" 1) $(clip "$agent" 2) $(count "$agent")" 'a new message replaces them'

seq 40 | sed 's|^|https://example.com/|' | save "$agent"
expect_text 15 "$(count "$agent")" 'no more than the menu has keys for'

{ echo '```'; seq 20000; echo '```'; } | save "$agent"
expect_text "$(seq 20000)" "$(clip "$agent" 1)" 'a long one'

tmux_ set-buffer -b clip-9999-1 gone
tmux_ set-buffer mine
# shellcheck disable=SC2016
printf '{"last_assistant_message":"```\\nfrom the hook\\n```"}' | save "$agent" hook
expect_text 'from the hook' "$(clip "$agent" 1)" 'a hook'
expect_text 0 "$(count 9999)" 'those of a closed pane are dropped'
expect_text mine "$(tmux_ show-buffer)" 'the buffer to paste is still yours'

for payload in '{}' 'not json' ''; do
  printf '%s' "$payload" | save "$agent" hook
  expect_text '0 from the hook' "$? $(clip "$agent" 1)" "a hook with '$payload'"
done

echo 'https://example.com' | "$script" save
expect_text 0 "$?" 'outside tmux'

# The menu

terminal -f /dev/null new-session -d -x 120 -y 40 'sleep 600'
terminal set-option -g default-terminal xterm-256color
terminal set-option -s set-clipboard on
terminal new-window "TERM=xterm-256color tmux -S '$socket' attach -t test:2"
screen() { terminal capture-pane -p; }
on_screen() { screen | grep -cF -- "$1"; }
press() { terminal send-keys C-a "$@"; }
clipboard() { terminal show-buffer; }

save "$agent" <<'MD'
```
-x #S #[fg=red] ## #(touch pwned) #{pane_id}
```
```
first
second
```
```
ñññññññññññññññññññññññññññññññññññññññññññññññññ
```
MD

tmux_ select-window -t :2
tmux_ select-pane -t "$agent"
expect_soon 1 'the terminal shows the window' on_screen ' ● 2 '
press y
expect_soon 1 'a label is shown as it is' on_screen '-x #S #[fg=red] ## #(touch pwned) #{pane_id}'
expect_text 1 "$(on_screen 'first (2 lines)')" 'a label of several lines'
expect_text 1 "$(on_screen 'ñññ…')" 'a long label'
expect_text 0 "$(on_screen other)" 'only those of the pane'
terminal send-keys 2
expect_soon 'first
second' 'the clipboard gets the one chosen' clipboard
expect_text 'first
second' "$(tmux_ show-buffer)" 'and so does prefix-p'

press y
expect_soon 1 'the menu again' on_screen 'ñññ…'
expect_text 0 "$(on_screen 'first (2 lines)')" 'without the one copied'
terminal send-keys 1
expect_soon '-x #S #[fg=red] ## #(touch pwned) #{pane_id}' 'another one' clipboard

tmux_ select-pane -t "$shell"
press y
expect_soon 1 'a pane without any offers those of its window' on_screen 'other'
expect_text 1 "$(on_screen 'ñññ…')" 'of every agent in it'
terminal send-keys 2
expect_soon other 'numbered through' clipboard

press y
expect_soon 1 'the last one' on_screen 'ñññ…'
terminal send-keys 1
expect_soon 0 'is gone as well' count "$agent"
press y
expect_soon 1 'nothing is left once all are copied' on_screen 'Nothing to copy here'

tmux_ select-window -t :1
press y
expect_soon 1 'a window without any says so' on_screen 'Nothing to copy here'

report
