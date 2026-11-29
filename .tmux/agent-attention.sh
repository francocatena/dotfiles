#!/bin/sh
# Mark the tmux window an AI agent (Claude Code, OpenCode) runs in, so the
# status line can show what it is doing.
#
#   agent-attention.sh working   agent is busy
#   agent-attention.sh blocked   agent waits for you (permission, question)
#   agent-attention.sh done      agent finished its turn
#   agent-attention.sh clear     nothing to show (idle)
#
# Add "hook" when called from a Claude Code hook: its JSON on stdin tells
# whether the main agent or a subagent speaks. A block is only lifted by the
# one that got blocked, so busy subagents do not hide a pending question.
#
# Relies on $TMUX_PANE and never fails.

[ -n "$TMUX_PANE" ] || exit 0
command -v tmux >/dev/null 2>&1 || exit 0

state=$1
who=main

# Without jq everything counts as the main agent
if [ "${2:-}" = hook ] && command -v jq >/dev/null 2>&1; then
  subagent=$(jq -r '.agent_id // empty' 2>/dev/null)
  [ -n "$subagent" ] && who=$subagent
fi

option() {
  tmux show-options -wqv -t "$TMUX_PANE" "$1" 2>/dev/null
}

mark() {
  tmux set-option -w -t "$TMUX_PANE" @agent "$1" 2>/dev/null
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

blocker=
[ "$(option @agent)" = blocked ] && blocker=$(option @agent-blocker)

case $state in
  working)
    if [ "$who" = main ]; then
      # A blocked subagent still needs you, whatever the main agent does
      [ -n "$blocker" ] && [ "$blocker" != main ] && exit 0
    else
      # Subagents only speak up to lift their own block
      [ "$blocker" = "$who" ] || exit 0
    fi

    mark working
    ;;
  blocked)
    tmux set-option -w -t "$TMUX_PANE" @agent-blocker "$who" 2>/dev/null
    announce blocked
    ;;
  done)
    [ -n "$blocker" ] && [ "$blocker" != main ] && exit 0

    announce done
    ;;
  clear)
    unmark
    ;;
esac

exit 0
