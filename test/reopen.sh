#!/bin/sh
# Tests for bin/reopen: tabs with stand-ins for Claude Code, on a tmux server
# that ends and another one that brings them back

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

export REOPEN_DIR="$home/saved"
mkdir -p "$home/.claude/sessions" "$home/fast" "$home/plain" "$home/it's #S here"
printf '#!/bin/sh\nexec /bin/sleep 0.3\n' > "$home/fast/sleep"
chmod +x "$home/fast/sleep"

reopen() { PATH="$home/fast:$PATH" in_tmux "$root/bin/reopen" "$@"; }

# Notes its session, as Claude Code does, and what it was called with
stub claude <<'SH'
[ "$1" = --resume ] && id=$2 || id=$1
config=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
echo "$id $config" >> "$HOME/configurations"
printf '%s|' "$@" >> "$HOME/called"
echo >> "$HOME/called"
jq -n --arg id "$id" --arg cwd "$PWD" --argjson pid $$ \
  '{kind: "interactive", sessionId: $id, cwd: $cwd, pid: $pid}' > "$config/sessions/$$.json"
# Waits as jq, as macOS does not tell the environment of its own programs, sh
# among them
exec jq .
SH

# server: a new one. Its shells wait for commands, like yours
server() {
  tmux_ -f /dev/null new-session -d -s "$1" -x 150 -y 30 'sleep 600'
  tmux_ set-option -g default-command "PS1='> ' exec sh"
}

# tab NAME FOLDER SESSION: one with a session, started from its shell
tab() {
  tmux_ new-window -d -n "$1" -c "$(printf '%s' "$2" | sed 's/#/##/g')"
  tmux_ send-keys -t ":{end}" "claude $3" Enter
  expect_soon 1 "$1 starts" eval "cat '$home'/.claude/sessions/*.json | grep -c '\"$3\"'"
}
saved() { cat "$home/saved/$1.tsv"; }
started() { tmux_ display-message -p '#{start_time}'; }
names() { tmux_ list-windows -F '#{window_name}' | tail -n +2 | paste -s -d , -; }

expect_text 'reopen: open tmux first' "$(reopen 2>&1)" 'without tmux'

server first
first=$(started)
expect_text 'Nothing saved from an earlier tmux' "$(reopen)" 'the first time'
reopen save
expect_text no "$([ -e "$home/saved" ] || echo no)" 'no sessions, nothing to save'

tab shop "$home/plain" s1
tab "it's \"#S\" \$(touch pwned)" "$home/it's #S here" s2
tab gone "$home/plain" s3
tmux_ new-window -d -n 'no session'
echo '{"kind": "interactive", "pid"' > "$home/.claude/sessions/0.json"
echo '{"kind": "interactive", "sessionId": "dead", "cwd": "/", "pid": 999999}' > "$home/.claude/sessions/1.json"

# tmux expands a name when it is given
tmux_ rename-window -t :2 "it's \"##S\" \$(touch pwned)"
reopen save
tab_=$(printf '\t')
expect_text "shop$tab_$home/plain${tab_}s1
it's \"#S\" \$(touch pwned)$tab_$home/it's #S here${tab_}s2
gone$tab_$home/plain${tab_}s3" "$(saved "$first")" 'the tabs with a session, in order'

expect_text 'Nothing saved from an earlier tmux' "$(reopen list)" 'its own are not an earlier one'
expect_match '*shop: already open*' "$(reopen one shop)" 'one that is open'

# One closed by mistake
tmux_ kill-window -t :shop
rm "$home"/.claude/sessions/*.json "$home/called"
expect_match '*  shop: opened*' "$(reopen one shop)" 'one closed by mistake'
model=$(sed -n 's/^model=//p' bin/reopen)
expect_soon "--resume|s1|--model|$model|--remote-control|shop|" 'with its session, model and name' cat "$home/called"

# A restart

tmux_ kill-server
rm -f "$home"/.claude/sessions/*.json "$home/called"
sed "s|^gone$tab_.*|gone$tab_$home/nowhere${tab_}s3|" "$home/saved/$first.tsv" > "$home/edited"
mv "$home/edited" "$home/saved/$first.tsv"
sleep 1.1
server second
second=$(started)

expect_match "From *:
  shop: $home/plain
  it's \"#S\" \$(touch pwned): $home/it's #S here
  gone: its folder is gone, $home/nowhere" "$(reopen list)" 'what it would open'
expect_text '' "$(names)" 'which opens nothing'

expect_match "From *:
  shop: opened
  it's \"#S\" \$(touch pwned): opened
  gone: its folder is gone, $home/nowhere
A long session *" "$(reopen)" 'it opens them'
expect_text "shop,it's \"#S\" \$(touch pwned)" "$(names)" 'by their names'
expect_soon "--resume|s1|--model|$model|--remote-control|shop|
--resume|s2|--model|$model|--remote-control|it's \"#S\" \$(touch pwned)|" 'with their sessions' cat "$home/called"
expect_text no "$(find "$home" -name pwned | grep . || echo no)" 'a name runs nothing'

expect_match '*shop: already open*touch pwned): already open*' "$(reopen)" 'a second time nothing opens'
reopen save
expect_text 2 "$(saved "$second" | grep -c .)" 'and they are saved as of this one'
expect_text "$home/it's #S here" "$(saved "$second" | tail -n 1 | cut -f 2)" 'in their folders'
expect_text 3 "$(saved "$first" | grep -c .)" 'the earlier ones are still there'

for time in 1000000001 1000000002 1000000003 1000000004; do touch "$home/saved/$time.tsv"; done
reopen save
expect_text 5 "$(find "$home/saved" -name '*.tsv' | grep -c .)" 'only five are kept'
expect_text yes "$([ -e "$home/saved/$first.tsv" ] && [ -e "$home/saved/$second.tsv" ] && echo yes)" 'the last ones'

# Another account, with a configuration folder of its own
# whose notes are a link to those of ~/.claude

second_account="$home/.claude-it's two"
mkdir -p "$second_account" "$home/.claude-it's"
ln -s ../.claude/sessions "$second_account/sessions"
tmux_ new-window -d -n theirs -c "$home/plain"
tmux_ send-keys -t ':{end}' "CLAUDE_CONFIG_DIR=\"$second_account\" claude s4" Enter
expect_soon 1 'a session of another account' grep -c "^s4 $second_account\$" "$home/configurations"
expect_soon 1 'noted in its folder' eval "cat \"$second_account\"/sessions/*.json | grep -c s4"
reopen save
expect_text "theirs$tab_$home/plain${tab_}s4$tab_$second_account" "$(saved "$second" | tail -n 1)" 'is saved with its folder'
expect_text 3 "$(saved "$second" | head -n 1 | tr "$tab_" '\n' | grep -c .)" 'those of ~/.claude without one'
tmux_ kill-window -t :theirs

# With notes of its own too
rm "$second_account/sessions" "$home/configurations"
mkdir "$second_account/sessions"
expect_match '*theirs: opened*' "$(reopen one theirs)" 'it opens'
expect_soon "s4 $second_account" 'with its folder' cat "$home/configurations"
reopen save
expect_text "s4$tab_$second_account" "$(saved "$second" | tail -n 1 | cut -f 3-)" 'and is saved so again'

# A folder with an .env: zsh asks, and gets a no
tmux_ kill-window -a -t :1 2> /dev/null || tmux_ kill-window -a -t :0
rm -f "$home"/.claude/sessions/*.json "$home/called"
tmux_ set-option -g default-command "printf 'Source it? '; read -r answer; echo \"\$answer\" > '$home/answer'; PS1='> ' exec sh"
expect_match '*shop: opened*' "$(reopen one shop)" 'a folder with an .env'
expect_soon n 'is not loaded' cat "$home/answer"
expect_soon 1 'and the session starts' grep -c s1 "$home/called"

# A Claude Code that asks whether to trust the folder has noted no session yet

stub ps <<'SH'
case "$*" in
  *etime*) /bin/ps "$@" | sed "s/ 00:\([0-9]\)/ $(cat "$HOME/age"):\1/" ;;
  *) exec /bin/ps "$@" ;;
esac
SH
mkdir "$home/asking"
ln -s "$(command -v jq)" "$home/asking/claude"
tmux_ set-option -g default-command "PS1='> ' exec sh"
tmux_ new-window -d -n asks
tmux_ send-keys -t :asks "'$home/asking/claude' ." Enter
sleep 1
echo 00 > "$home/age"
expect_text '' "$(reopen save 2>&1)" 'a session that just starts'
echo 05 > "$home/age"
expect_text 'reopen: asks: its Claude has not noted a session, so it is not saved' "$(reopen save 2>&1)" 'one that cannot be saved is told'
expect_text 0 "$(grep -c asks "$home/saved/$second.tsv")" 'and is not'

reopen one > /dev/null 2>&1; expect_text 1 $? 'one of no name'
reopen everything > /dev/null 2>&1; expect_text 1 $? 'an unknown word'

report
