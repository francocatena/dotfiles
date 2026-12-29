#!/bin/sh
# Tests for .tmux/agent-attention.sh and the tab dots in .tmux.conf, on a tmux
# server and a home directory of their own. The events are the ones Claude Code
# sends, as recorded from real sessions.
#
#   test/agent-attention.sh

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

script=$root/.tmux/agent-attention.sh
mkdir -p "$home/.claude/sessions"

# The agent's window is 2
start_tmux
tmux_ new-window -d -t :2 'sleep 600'
pane=$(tmux_ display-message -p -t :2 '#{pane_id}')

run() { TMUX=$socket,1,0 TMUX_PANE=$pane "$script" "$@"; }

# event STATE NAME [JSON FIELDS]: a hook of the main agent, or of the agent_id
# in the fields
event() {
  printf '{"session_id":"s1","hook_event_name":"%s"%s}' "$2" "${3:+,$3}" | run "$1" hook
}

prompt() { event working UserPromptSubmit; }
ask() { event blocked PreToolUse "$question"; event blocked PermissionRequest "$question"; }
finished() { event working PostToolUse "$1"; }

# session STATUS [SECONDS]: what Claude Code notes, SECONDS from now
session() {
  printf '{"sessionId":"s1","status":"%s","statusUpdatedAt":%s000}' \
    "$1" "$(($(date +%s) + ${2:-0}))" > "$home/.claude/sessions/1.json"
}

# Make the mark old, as if the last event was a while ago
age() { tmux_ set-option -w -t :2 @agent-since "$(($(date +%s) - 60))"; }

reset() {
  rm -f "$home/.claude/sessions/1.json"
  tmux_ select-window -t :1

  for option in @agent @agent-pane @agent-since @agent-before @agent-blocker @agent-blocker-call; do
    tmux_ set-option -w -u -t :2 "$option"
  done
  tmux_ set-option -p -u -t :2 @shell
}

# expect STATE DESCRIPTION
expect() {
  expect_text "$1" "$(tmux_ display-message -p -t :2 '#{E:@state}')" "$2"
}

question='"tool_name":"AskUserQuestion","tool_input":{"questions":[]}'
answered='"tool_name":"AskUserQuestion","tool_input":{"questions":[],"answers":{"a":"b"}}'
one='"tool_name":"Bash","tool_input":{"command":"touch one"}'
two='"tool_name":"Bash","tool_input":{"command":"touch two"}'
sub='"agent_id":"a1"'
shell='"background_tasks":[{"id":"b1","type":"shell","status":"running"}]'
agent='"background_tasks":[{"id":"a1","type":"subagent","status":"running"}]'

# A turn

reset; prompt; expect working 'a prompt'
finished "$one"; expect working 'a tool finishes'
event "done" Stop '"background_tasks":[]'; expect "done" 'the turn ends'
tmux_ select-window -t :2; sleep 0.3; expect '' 'done, once seen'

reset; prompt; tmux_ select-window -t :2; event "done" Stop; expect '' 'the turn ends while you watch'
reset; prompt; event clear SessionEnd; expect '' 'the session ends'

# Questions and permissions

reset; prompt; ask; expect blocked 'a question'
finished "$answered"; expect working 'a question answered'

reset; prompt; ask; finished "$one"; expect blocked 'a parallel call finishes, a question open'
event working PostToolUseFailure "$two"; expect blocked 'a parallel call fails, a question open'
finished "$answered"; expect working 'the question answered after them'

reset; prompt; event blocked PermissionRequest "$one"; expect blocked 'a permission'
finished "$two"; expect blocked 'another command finishes, a permission pending'
finished "$one"; expect working 'the permitted command finishes'

reset; prompt; event blocked PermissionRequest "$one"; event blocked PermissionRequest "$two"
finished "$one"; expect blocked 'the second of two permissions pending'
finished "$two"; expect working 'both permitted'

reset; prompt; event blocked Notification; finished "$one"; expect working 'an elicitation, then work'

# A question is there until you answer, also when you looked at it

reset; prompt; ask; tmux_ select-window -t :2; sleep 0.3; expect blocked 'a question, seen'
tmux_ select-window -t :1; sleep 0.3; expect blocked 'and left without an answer'
reset; prompt; tmux_ select-window -t :2; ask; expect blocked 'a question while you watch'
tmux_ select-window -t :1; sleep 0.3; expect blocked 'left without an answer'
finished "$answered"; expect working 'and answered later'
reset; prompt; ask; event clear SessionEnd; expect '' 'the session ends with a question open'
reset; prompt; ask; event "done" StopFailure; expect "done" 'the turn fails with a question open'

# Subagents

reset; prompt; event blocked PermissionRequest "$sub,$one"
finished "$two"; expect blocked 'the main agent works, a subagent blocked'
finished "$sub,$two"; expect blocked 'a parallel call of the blocked subagent'
finished "$sub,$one"; expect working 'the subagent permitted'

reset; prompt; ask; finished "$sub,$one"; expect blocked 'a subagent works, a question open'

reset; prompt; event "done" Stop "$agent"; expect background 'the turn ends, a subagent goes on'
finished "$sub,$one"; expect background 'it works in the background'
event blocked PermissionRequest "$sub,$one"; expect blocked 'it needs a permission'
finished "$sub,$one"; expect background 'and gets it'
event working SubagentStop "$sub,$agent"; expect "done" 'it finishes'

# Background shells

reset; prompt; event "done" Stop "$shell"; expect background 'the turn ends, a shell goes on'
event working SubagentStop "$sub,$shell"; expect background 'an unrelated subagent stops'
tmux_ select-window -t :2; sleep 0.3; expect background 'background work, seen'

# Interrupts

reset; prompt; session idle; event interrupt Interrupt; expect '' 'an interrupt'
reset; prompt; ask; session idle; event interrupt Interrupt; expect '' 'an interrupt at a question'
reset; prompt; session shell; event interrupt Interrupt
expect_soon background 'an interrupt, a shell goes on' tmux_ display-message -p -t :2 '#{E:@state}'

# Corrections by the session's status

settle() { run settle s1; }

reset; prompt; settle; expect working 'no status'
mkdir -p "$home/.claude-two/sessions"
session idle 1; mv "$home/.claude/sessions/1.json" "$home/.claude-two/sessions"
settle; expect '' 'idle, in the folder of another account'
rm -r "$home/.claude-two"
reset; prompt
session idle -60; settle; expect working 'a prompt not noted yet'
session busy; settle; expect working 'busy'
session idle 1; settle; expect '' 'idle, without a hook'
session shell 1; prompt; settle; expect background 'only a shell left, without a hook'
session idle 1; settle; expect "done" 'the background work ended'
reset; prompt; age; session waiting -90; settle; expect blocked 'waiting, marked as working'
reset; prompt; session waiting -1; settle; expect working 'an answer not noted yet'
reset; prompt; ask; age; session busy; settle; expect working 'permitted, still running'
reset; prompt; ask; session busy -60; settle; expect blocked 'a question not noted yet'
reset; prompt; event "done" Stop "$agent"; session busy -60; settle; expect background 'busy with a subagent'
reset; session waiting -90; settle; expect blocked 'waiting, not marked'
reset; prompt; event "done" Stop; age; session waiting -90; settle; expect blocked 'waiting, marked as done'

# No hook tells of a question cancelled with Escape or a permission denied

reset; prompt; ask; age; session idle; settle; expect '' 'cancelled'
reset; prompt; ask; age; session busy; settle; expect working 'denied, it goes on'
reset; prompt; ask; age; session shell; settle; expect background 'cancelled, a shell goes on'
reset; prompt; event blocked PermissionRequest "$sub,$one"; age; session busy; settle
expect working 'denied to a subagent'
reset; prompt; event blocked PermissionRequest "$sub,$one"; age; session idle; settle
expect '' 'cancelled, asked by a subagent'
reset; prompt; ask; age; session busy -90; settle; expect working 'it never waited'
reset; prompt; ask; age; session waiting -90; settle; expect blocked 'it still waits'

# Two agents in a window. The other one, in a pane of its own, is idle

reset; other=$(tmux_ split-window -d -P -F '#{pane_id}' -t :2 'sleep 600')
aside() { TMUX=$socket,1,0 TMUX_PANE=$other "$script" "$@"; }
prompt; ask; age; session idle; aside settle s1; expect blocked "an idle one leaves another's question"
aside clear; expect blocked 'also when it ends'
session waiting -90; run clear; expect '' 'its own agent ends'
age; aside settle s1; expect blocked 'one that waits marks it'
tmux_ kill-pane -t "$other"; sleep 0.3; expect '' 'its pane is killed'
other=$(tmux_ split-window -d -P -F '#{pane_id}' -t :2 'sleep 600'); aside blocked
tmux_ resize-pane -t "$other" -y 5; sleep 0.3; expect blocked 'a pane resized'
tmux_ respawn-pane -k -t "$other" 'sleep 0.2'; sleep 0.8; expect '' 'its program ends, and the pane with it'
reset; session busy; settle; expect working 'a turn no hook tells of, as after a ! command'
reset; prompt; event "done" Stop; age; session busy; settle; expect working 'or after one finished'
reset; prompt; event "done" Stop; session busy -60; settle; expect "done" 'finished, not noted yet'
reset; prompt; age; tmux_ select-window -t :2; event "done" Stop; session busy -60; settle; expect '' 'finished while you look, not noted yet'

# The status line asks for them. With /bin/bash, as Claude Code runs it: on
# macOS that is 3.2, which shellcheck does not check for

# status_line [PROJECT]
status_line() {
  printf '{"session_id":"s1","session_name":"","model":{"display_name":"Opus"},"workspace":{"current_dir":"/tmp","project_dir":"%s"}}' "${1:-/tmp}" |
    TMPDIR=$home TMUX=$socket,1,0 TMUX_PANE=$pane COLUMNS=80 /bin/bash claude/statusline-command.sh
}

reset; prompt; ask; age; session busy
case $(status_line 2>&1) in
  *error*) shown=error ;;
  *Opus*) shown=yes ;;
  *) shown=no ;;
esac
expect_text yes "$shown" 'the status line shows'
sleep 2; expect working 'and corrects the mark'
reset; session busy; status_line > /dev/null 2>&1; sleep 2; expect working 'also a missing one'

# It also tells Mate, by its project

mate() { tmux_ show-options -pqv -t :2 @mate; }
status_line > /dev/null 2>&1; expect_text '' "$(mate)" 'another project is not Mate'
status_line "$home/git/mate" > /dev/null 2>&1; expect_text 1 "$(mate)" 'Mate'
status_line "$home/git/mate" > /dev/null 2>&1; expect_text 1 "$(mate)" 'still Mate'
event "done" Stop; expect_text 1 "$(mate)" 'Mate, done'
status_line "$home/git/mate-two" > /dev/null 2>&1; expect_text '' "$(mate)" 'a session of another project follows'
status_line "$home/git/mate" > /dev/null 2>&1
event clear SessionEnd; expect_text '' "$(mate)" 'Mate ends'

# OpenCode, which sends no JSON

reset; run working; expect working 'OpenCode works'
run blocked; expect blocked 'OpenCode asks'
run working; expect working 'OpenCode answered'
run "done"; expect "done" 'OpenCode finishes'
"$script" working; expect "done" 'outside tmux'

# Shell commands

reset; tmux_ set-option -p -t :2 @shell working; expect shell 'a command runs'
prompt; expect working 'an agent goes first'
reset; tmux_ set-option -p -t :2 @shell "done"; expect "done" 'a command finished'
tmux_ select-window -t :2; sleep 0.3; expect '' 'a finished command, seen'

report
