#!/bin/sh
# Mark the tmux window an AI agent (Claude Code, OpenCode) runs in, so the
# status line can show what it is doing.
#
#   agent-attention.sh working   agent is busy
#   agent-attention.sh blocked   agent waits for you (permission, question)
#   agent-attention.sh done      agent finished its turn
#   agent-attention.sh clear     nothing to show (idle)
#
# Meant to be called from agent hooks: relies on $TMUX_PANE and never fails.

[ -n "$TMUX_PANE" ] || exit 0
command -v tmux >/dev/null 2>&1 || exit 0

case "$1" in
  working)
    tmux set-option -w -t "$TMUX_PANE" @agent working 2>/dev/null
    ;;
  blocked|done)
    # Nothing to announce when you are already looking at the window
    watching=$(tmux display-message -p -t "$TMUX_PANE" \
      '#{&&:#{window_active},#{session_attached}}' 2>/dev/null)

    if [ "$watching" = 1 ]; then
      tmux set-option -w -u -t "$TMUX_PANE" @agent 2>/dev/null
    else
      tmux set-option -w -t "$TMUX_PANE" @agent "$1" 2>/dev/null
    fi
    ;;
  clear)
    tmux set-option -w -u -t "$TMUX_PANE" @agent 2>/dev/null
    ;;
esac

exit 0
