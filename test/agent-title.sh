#!/bin/sh
# Tests for .tmux/agent-title.sh, and for the status line picking up a /rename

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

script=$root/.tmux/agent-title.sh
transcript=$home/transcript.jsonl

start_tmux
tmux_ new-window -d -t :2 'sleep 600'
pane=$(tmux_ display-message -p -t :2 '#{pane_id}')

title() { TMUX=$socket,1,0 TMUX_PANE=$pane "$script" "$@"; }
hook() { printf '%s' "$1" | title hook; }
name() { tmux_ display-message -p -t :2 '#{window_name}'; }
automatic() { tmux_ display-message -p -t :2 '#{automatic-rename}'; }

reset() {
  tmux_ set-option -w -u -t :2 @agent-name
  tmux_ rename-window -t :2 sleep
  tmux_ set-option -w -t :2 automatic-rename on
}

reset; title 'Fix the login'; expect_text 'Fix the login' "$(name)" 'a session with a name'
title 'Fix the logout'; expect_text 'Fix the logout' "$(name)" 'renamed'
title; expect_text 1 "$(automatic)" 'the name taken away'

reset; title 'A title that takes well over 32 characters'
expect_text 'A title that takes well over 32 …' "$(name)" 'a long name'
title 'Short'; expect_text Short "$(name)" 'renamed after a long one'

# Not to be expanded, by the shell nor by tmux
# shellcheck disable=SC2016
special='-x "$(date)" #S; ñandú'
reset; title "$special"; expect_text "$special" "$(name)" 'special characters'

reset; tmux_ rename-window -t :2 mine
title Theirs; expect_text mine "$(name)" 'a window you named'
title; expect_text "mine 0" "$(name) $(automatic)" 'a window you named, the session over'

reset; title Theirs; tmux_ rename-window -t :2 mine
title Other; expect_text mine "$(name)" 'a window you renamed after the session was named'

# Hooks

reset; hook '{"session_title":"From the hook"}'
expect_text 'From the hook' "$(name)" 'a hook with the title'
hook '{"session_id":"s1"}'; expect_text 'From the hook' "$(name)" 'a hook without it'
hook 'not json'; expect_text 'From the hook' "$(name)" 'a hook with something else'

cat > "$transcript" <<'JSON'
{"type":"custom-title","customTitle":"First"}
{"type":"user","message":"hello"}
{"type":"custom-title","customTitle":"Second"}
JSON
reset; hook "{\"transcript_path\":\"$transcript\"}"
expect_text Second "$(name)" 'the last /rename of the transcript'

# The status line, which runs right after a /rename

status_line() {
  printf '{"session_id":"s1","session_name":"%s","transcript_path":"%s","workspace":{"current_dir":"/tmp"}}' \
    "$1" "$transcript" |
    TMPDIR=$home TMUX=$socket,1,0 TMUX_PANE=$pane /bin/bash claude/statusline-command.sh > /dev/null 2>&1
}

reset; status_line Second; expect_soon Second 'the status line names the window' name
echo '{"type":"custom-title","customTitle":"Third"}' >> "$transcript"
status_line Third; expect_soon Third 'and again after a /rename' name
reset; status_line Third; expect_soon Third 'and gives back a name that got lost' name

expect_text '' "$(find "$home" -name 'claude-session-name*')" 'and no names in temporary files'

"$script" Outside; expect_text 'Third 0' "$(name) $?" 'outside tmux'

report
