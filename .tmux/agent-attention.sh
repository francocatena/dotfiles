#!/bin/sh
# Mark the tmux window an AI agent (Claude Code, OpenCode) runs in, so the
# status line can show what it is doing.
#
#   agent-attention.sh working   agent is busy
#   agent-attention.sh blocked   agent waits for you (permission, question)
#   agent-attention.sh done      agent finished its turn
#   agent-attention.sh clear     nothing to show (idle)
#   agent-attention.sh settle SESSION
#                                Claude Code fires no hook when you interrupt
#                                it, so the status line calls this to drop a
#                                "working" that is over, going by the status in
#                                ~/.claude/sessions (undocumented: without it
#                                the mark just stays)
#
# Add "hook" when called from a Claude Code hook. Its JSON on stdin tells:
#
# - whether the main agent or a subagent speaks. A block is only lifted by the
#   one that got blocked, so busy subagents do not hide a pending question
# - whether background work goes on after the main agent finished, which is
#   shown as a state of its own (background): you can talk to it meanwhile
#
# Relies on $TMUX_PANE and never fails.

[ -n "$TMUX_PANE" ] || exit 0
command -v tmux >/dev/null 2>&1 || exit 0

state=$1
who=main
event=
background=

# Without jq everything counts as the main agent, and nothing as background
if [ "${2:-}" = hook ] && command -v jq >/dev/null 2>&1; then
  payload=$(cat)

  subagent=$(printf '%s' "$payload" | jq -r '.agent_id // empty' 2>/dev/null)
  [ -n "$subagent" ] && who=$subagent

  event=$(printf '%s' "$payload" | jq -r '.hook_event_name // empty' 2>/dev/null)

  # Background tasks still going, leaving out the subagent that speaks (it is
  # about to stop). Empty when the hook does not say
  background=$(printf '%s' "$payload" | jq -r --arg self "$who" '
    if (.background_tasks | type) == "array" then
      [.background_tasks[]
        | select(.id != $self)
        | select((.status // "running") | test("complete|done|fail|kill|stop|cancel"; "i") | not)]
      | length
    else empty end' 2>/dev/null)
fi

option() {
  tmux show-options -wqv -t "$TMUX_PANE" "$1" 2>/dev/null
}

mark() {
  tmux set-option -w -t "$TMUX_PANE" @agent "$1" 2>/dev/null
  tmux set-option -w -t "$TMUX_PANE" @agent-since "$(date +%s)" 2>/dev/null
}

unmark() {
  tmux set-option -w -u -t "$TMUX_PANE" @agent 2>/dev/null
}

# Nothing to announce when you are already looking at the window
announce() {
  watching=$(tmux display-message -p -t "$TMUX_PANE" \
    '#{&&:#{window_active},#{session_attached}}' 2>/dev/null)

  if [ "$watching" = 1 ]; then unmark; else mark "$1"; fi
}

current=$(option @agent)
blocker=
[ "$current" = blocked ] && blocker=$(option @agent-blocker)

case $state in
  working)
    if [ "$who" = main ]; then
      # A blocked subagent still needs you, whatever the main agent does
      [ -n "$blocker" ] && [ "$blocker" != main ] && exit 0

      mark working
    elif [ "$blocker" = "$who" ]; then
      # Its own block is lifted: back to what was going on before
      if [ "$(option @agent-before)" = background ]; then
        mark background
      else
        mark working
      fi
    elif [ "$current" = background ]; then
      # The last piece of background work is over
      [ "$event" = SubagentStop ] && [ "$background" = 0 ] && announce "done"
    elif [ -z "$current" ] || [ "$current" = "done" ]; then
      # A subagent at work while the main agent is not
      [ "$event" = SubagentStop ] || mark background
    fi
    ;;
  blocked)
    [ "$current" = blocked ] ||
      tmux set-option -w -t "$TMUX_PANE" @agent-before "$current" 2>/dev/null
    tmux set-option -w -t "$TMUX_PANE" @agent-blocker "$who" 2>/dev/null

    announce blocked
    ;;
  done)
    [ -n "$blocker" ] && [ "$blocker" != main ] && exit 0

    if [ "${background:-0}" -gt 0 ]; then
      mark background
    else
      announce "done"
    fi
    ;;
  clear)
    unmark
    ;;
  settle)
    [ "$current" = working ] && command -v jq >/dev/null 2>&1 || exit 0

    # Only a status newer than the mark counts: a prompt marks the window
    # before Claude Code notes it is busy
    since=$(option @agent-since)
    status=$(cat ~/.claude/sessions/*.json 2>/dev/null |
      jq -r --arg id "${2:-}" --argjson since "${since:-0}" '
        select(.sessionId == $id and .statusUpdatedAt >= $since * 1000)
        | .status' 2>/dev/null | tail -n 1)

    case $status in
      idle) unmark ;;
      shell) mark background ;;
    esac
    ;;
esac

exit 0
