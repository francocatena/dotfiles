#!/bin/sh
# Mark the tmux window an AI agent (Claude Code, OpenCode) runs in, so the
# status line can show what it is doing. Tested by test/agent-attention.sh.
#
#   agent-attention.sh working    agent is busy
#   agent-attention.sh blocked    agent waits for you (permission, question)
#   agent-attention.sh done       agent finished its turn
#   agent-attention.sh clear      nothing to show (idle)
#   agent-attention.sh interrupt  you stopped it
#   agent-attention.sh settle SESSION
#                                 correct the mark by the status Claude Code
#                                 keeps in ~/.claude*/sessions, for what no hook
#                                 tells: a permission given to a slow command,
#                                 background work that ended, a turn started
#                                 by a command of yours (!), a question you
#                                 cancelled or a permission you denied. The
#                                 status line calls it. The status is
#                                 undocumented: without it the mark just stays
#
# Add "hook" when called from a Claude Code hook. Its JSON on stdin tells:
#
# - whether the main agent or a subagent speaks, and about which tool call. A
#   block is only lifted by the call that got blocked, so neither busy
#   subagents nor calls running next to a question hide it
# - whether background work goes on after the main agent finished, which is
#   shown as a state of its own (background): you can talk to it meanwhile
#
# Relies on $TMUX_PANE and never fails.

[ -n "${TMUX_PANE:-}" ] || exit 0
command -v tmux >/dev/null 2>&1 || exit 0

state=${1:-}
who=main
event=
call=
session=
background=0

# Without jq everything counts as the main agent, and nothing as background.
# A call is its tool and a checksum of its input, as permission requests bring
# no id; for the tools that ask you something the name alone, as their input
# comes back with your answer. Background tasks leave out the subagent that
# speaks: it is about to stop
if [ "${2:-}" = hook ] && command -v jq >/dev/null 2>&1; then
  payload=$(cat)
  fields=$(printf '%s' "$payload" | jq -r '
    (.agent_id // "main") as $who
    | $who, .hook_event_name // "", .session_id // "", .tool_name // "",
      ([.background_tasks[]?
        | select(.id != $who)
        | select((.status // "running") | test("complete|done|fail|kill|stop|cancel"; "i") | not)]
       | length)' 2>/dev/null)

  if [ -n "$fields" ]; then
    { read -r who; read -r event; read -r session; read -r call; read -r background; } <<EOF
$fields
EOF
  fi

  case $call in
    ''|AskUserQuestion|ExitPlanMode) ;;
    *) call=$call:$(printf '%s' "$payload" | jq -cS '.tool_input' 2>/dev/null | cksum | cut -d ' ' -f 1) ;;
  esac
fi

option() {
  tmux show-options -wqv -t "$TMUX_PANE" "$1" 2>/dev/null
}

set_option() {
  tmux set-option -w -t "$TMUX_PANE" "$1" "$2" 2>/dev/null
}

mark() {
  set_option @agent "$1"
  set_option @agent-since "$(date +%s)"
  set_option @agent-pane "$TMUX_PANE"
}

unmark() {
  tmux set-option -w -u -t "$TMUX_PANE" @agent 2>/dev/null
  set_option @agent-since "$(date +%s)"
}

# Whether the mark is of an agent in another pane of the window
others() {
  owner=$(option @agent-pane)
  [ -n "$owner" ] && [ "$owner" != "$TMUX_PANE" ]
}

# Nothing to announce when you are already looking at the window. A question is
# no announcement: it is there until you answer
announce() {
  watching=$(tmux display-message -p -t "$TMUX_PANE" \
    '#{&&:#{window_active},#{session_attached}}' 2>/dev/null)

  if [ "$watching" = 1 ]; then unmark; else mark "$1"; fi
}

block() {
  [ "$current" = blocked ] || set_option @agent-before "$current"
  set_option @agent-blocker "$who"
  set_option @agent-blocker-call "$call"
  mark blocked
}

# The status of a session, if it is at least as new as the mark: a prompt marks
# the window before Claude Code notes it is busy. While it waits for you the
# age says nothing, as the mark may be the wrong one, but give an answer just
# given a moment to be noted. Nor does it for a block of a while ago: a session
# that does not wait has nothing to answer
session_status() {
  # Another account has a folder of its own next to ~/.claude
  cat ~/.claude*/sessions/*.json 2>/dev/null |
    jq -r --arg id "$1" --arg current "$current" --argjson since "$(option @agent-since | grep . || echo 0)" '
      select(.sessionId == $id)
      | select(if .status == "waiting" then now - $since >= 2
               else .statusUpdatedAt >= $since * 1000
                 or ($current == "blocked" and now - $since >= 10) end)
      | .status' 2>/dev/null | tail -n 1
}

current=$(option @agent)
blocker=
[ "$current" = blocked ] && blocker=$(option @agent-blocker)

case $state in
  working)
    if [ -n "$blocker" ]; then
      [ "$blocker" = "$who" ] || exit 0

      # Another call of the same agent, that ran next to the blocked one
      blocked_call=$(option @agent-blocker-call)
      [ -n "$call" ] && [ -n "$blocked_call" ] && [ "$call" != "$blocked_call" ] && exit 0

      # Its own block is lifted: a subagent goes back to what was going on
      if [ "$who" != main ] && [ "$(option @agent-before)" = background ]; then
        mark background
      else
        mark working
      fi
    elif [ "$who" = main ]; then
      mark working
    elif [ "$current" = background ]; then
      # The last piece of background work is over
      [ "$event" = SubagentStop ] && [ "$background" = 0 ] && announce "done"
    elif [ -z "$current" ] || [ "$current" = "done" ]; then
      # A subagent at work while the main agent is not
      [ "$event" = SubagentStop ] || mark background
    fi
    ;;
  blocked)
    block
    ;;
  done)
    [ -n "$blocker" ] && [ "$blocker" != main ] && exit 0

    if [ "$background" -gt 0 ]; then
      mark background
    else
      announce "done"
    fi
    ;;
  clear)
    others || unmark
    # Set by the status line, which is gone too
    tmux set-option -p -u -t "$TMUX_PANE" @mate 2>/dev/null
    ;;
  interrupt)
    unmark

    # Shells it left running still show, once its status is noted
    [ -n "$session" ] && (sleep 1; "$0" settle "$session") >/dev/null 2>&1 &
    ;;
  settle)
    command -v jq >/dev/null 2>&1 || exit 0
    status=$(session_status "${2:-}")
    current=$(option @agent)

    # Leave another agent's mark alone, unless this one waits for you
    [ -n "$current" ] && [ "$status" != waiting ] && others && exit 0

    # Idle means that nothing goes on, in the background either
    case $status:$current in
      waiting:blocked) ;;
      waiting:*) block ;;
      busy:blocked|busy:done|busy:) mark working ;;
      shell:working|shell:blocked|shell:) mark background ;;
      idle:working|idle:blocked) unmark ;;
      idle:background) announce "done" ;;
    esac
    ;;
esac

exit 0
