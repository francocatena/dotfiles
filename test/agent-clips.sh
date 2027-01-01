#!/bin/sh
# Tests for .tmux/agent-clips.sh. The menu is used for real: the client runs
# within a second tmux, which stands in for the terminal and its clipboard

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

script=$root/.tmux/agent-clips.sh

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

start_terminal 2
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
press C-a y
expect_soon 1 'a label is shown as it is' on_screen '-x #S #[fg=red] ## #(touch pwned) #{pane_id}'
expect_text 1 "$(on_screen 'first (2 lines)')" 'a label of several lines'
expect_text 1 "$(on_screen 'ñññ…')" 'a long label'
expect_text 0 "$(on_screen other)" 'only those of the pane'
press 2
expect_soon 'first
second' 'the clipboard gets the one chosen' clipboard
expect_text 'first
second' "$(tmux_ show-buffer)" 'and so does prefix-p'

press C-a y
expect_soon 1 'the menu again' on_screen 'ñññ…'
expect_text 0 "$(on_screen 'first (2 lines)')" 'without the one copied'
press 1
expect_soon '-x #S #[fg=red] ## #(touch pwned) #{pane_id}' 'another one' clipboard

tmux_ select-pane -t "$shell"
press C-a y
expect_soon 1 'a pane without any offers those of its window' on_screen 'other'
expect_text 1 "$(on_screen 'ñññ…')" 'of every agent in it'
press 2
expect_soon other 'numbered through' clipboard

press C-a y
expect_soon 1 'the last one' on_screen 'ñññ…'
press 1
expect_soon 0 'is gone as well' count "$agent"
press C-a y
expect_soon 1 'nothing is left once all are copied' on_screen 'Nothing to copy here'

tmux_ select-window -t :1
press C-a y
expect_soon 1 'a window without any says so' on_screen 'Nothing to copy here'

# The files

mkdir -p "$home/work/shots/old" "$home/elsewhere"
work=$(cd "$home/work" && pwd -P)
cd "$work" || exit 1
# shellcheck disable=SC2016
touch notes.md run.sh .env "shots/one.png" "shots/two.JPG" "shots/old/three.webp" 'shots/it'\''s a "ñandú" $(touch pwned).png' \
  'shots/-v.png' "$home/elsewhere/My last shot.png" "$home/elsewhere/#[fg=red]#{pane_id}.svg"
cd "$root" || exit 1

tmux_ new-window -d -t :3 -c "$work" 'sleep 600'
viewer=$(tmux_ list-panes -t :3 -F '#{pane_id}')
file() { tmux_ show-buffer -b "file-${viewer#%}-$1" 2> /dev/null; }
files() { tmux_ list-buffers -F '#{buffer_name}' | grep -c "^file-${viewer#%}-"; }
# only MESSAGE: the files found in it, by their path from the folder
only() {
  tmux_ list-buffers -F '#{buffer_name}' | grep '^file-' | while read -r name; do tmux_ delete-buffer -b "$name"; done
  printf '%s\n' "$1" | save "$viewer"
  number=1
  while found=$(file "$number"); [ -n "$found" ]; do
    printf '%s|' "${found#"$work/"}"
    number=$((number + 1))
  done
}

expect_text 'shots/one.png|' "$(only "It is in $work/shots/one.png.")" 'an absolute path, at the end of a sentence'
expect_text "$home/elsewhere/My last shot.png|" "$(only 'See ~/elsewhere/My last shot.png now')" 'one from home, with spaces'
expect_text "$home/elsewhere/My last shot.png|" "$(only 'See ~/elsewhere/My\ last\ shot.png')" 'escaped spaces'
expect_text "$home/elsewhere/My last shot.png|" "$(only "file://$home/elsewhere/My%20last%20shot.png")" 'an address'
expect_text 'shots/one.png|' "$(only 'The **shots/one.png**, ./shots/one.png and [this](shots/one.png).')" 'once, however it is written'
expect_text 'notes.md|' "$(only 'Changed notes.md:12:3, and notes.md#L4-L9')" 'with a line'
# shellcheck disable=SC2016
expect_text 'shots/it'\''s a "ñandú" $(touch pwned).png|' \
  "$(only 'Look: `shots/it'\''s a "ñandú" $(touch pwned).png`')" 'quotes, accents and a command in a name'
expect_text 'shots/one.png|shots/two.JPG|run.sh|notes.md|' \
  "$(only 'run.sh, notes.md, shots/one.png and shots/two.JPG')" 'images first'
# shellcheck disable=SC2016
expect_text 'shots/one.png|shots/old/three.webp|' "$(only 'In `shots/`:
- one.png
- missing.png

And in `shots/old`:
- three.webp')" 'a folder and then its files'
# shellcheck disable=SC2016
expect_text 'shots/one.png|' "$(only '```
shots/one.png
```')" 'in a block'
expect_text '' "$(only 'Nothing: shots, ../, /, // and /dev/null, shots/missing.png')" 'only files that exist'

only 'shots/one.png shots/two.JPG' > /dev/null
echo 'Done.' | save "$viewer"
expect_text 2 "$(files)" 'a message without files leaves the earlier ones'
echo 'notes.md' | save "$viewer"
expect_text 1 "$(files)" 'and another with some replaces them'

# Seen for real in the menu, with Quick Look stood in for

echo 'echo Darwin' | stub uname
# shellcheck disable=SC2016
echo 'printf "%s|" "$@" >> "$HOME/seen"' | stub qlmanage
# The application in front is 77. What is to come there is told
# shellcheck disable=SC2016
echo 'for last; do :; done; case $last in *[!0-9]*) echo 77 ;; 77) echo "back" >> "$HOME/seen" ;; *) ;; esac' | stub osascript

# shellcheck disable=SC2016
save "$viewer" <<'MD'
Made `shots/it's a "ñandú" $(touch pwned).png`, shots/-v.png and ~/elsewhere/#[fg=red]#{pane_id}.svg, see notes.md
```
a block
```
MD
tmux_ select-window -t :3
press C-a y
expect_soon 1 'the menu has both' on_screen 'Copy or see'
expect_text '1 1' "$(on_screen 'a block') $(on_screen '(2)')" 'the block comes first'
expect_text 1 "$(on_screen '#[fg=red]#{pane_id}.svg')" 'a path is shown as it is'
expect_text 1 "$(on_screen 'See the 3 images')" 'all of the images together'
press 2
# shellcheck disable=SC2016
expect_soon '-p|'"$work"'/shots/it'\''s a "ñandú" $(touch pwned).png|back' 'the one chosen opens' cat "$home/seen"
rm "$home/seen"

press C-a y
expect_soon 1 'the menu still has it' on_screen 'pwned'
press v
# shellcheck disable=SC2016
expect_soon '-p|'"$work"'/shots/it'\''s a "ñandú" $(touch pwned).png|'"$work/shots/-v.png|$home"'/elsewhere/#[fg=red]#{pane_id}.svg|back' \
  'the three open' cat "$home/seen"
rm "$home/seen"
expect_text '' "$(find "$home" "$root" -maxdepth 3 -name pwned)" 'no name runs as a command'

rm "$work/shots/-v.png"
press C-a y
expect_soon 1 'one deleted since is left out' on_screen 'See the 2 images'
press q

# On Linux

echo 'echo Linux' | stub uname
# shellcheck disable=SC2016
echo 'printf "%s|" "$@" >> "$HOME/seen"' | stub xdg-open
chmod +x "$work/run.sh"
touch "$work/app.desktop"
echo 'shots/one.png shots/two.JPG run.sh app.desktop' | save "$viewer"
tmux_ set-environment -r -t test DISPLAY
tmux_ set-environment -r -t test WAYLAND_DISPLAY
press C-a y
expect_soon 1 'without a screen, only what to copy' on_screen '─ Copy ─'
expect_text 0 "$(on_screen one.png)" 'and no files'
press q
tmux_ set-environment -t test DISPLAY :0
press C-a y
expect_soon 1 'with one, the files' on_screen 'one.png'
expect_text '0 0 0' "$(on_screen run.sh) $(on_screen app.desktop) $(on_screen 'See the')" 'without programs, nor all together'
press 2
expect_soon "$work/shots/one.png|" 'it opens' cat "$home/seen"

report
