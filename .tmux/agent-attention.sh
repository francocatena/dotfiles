#!/bin/sh
# Mark the tmux window an AI agent (Claude Code, OpenCode) runs in, so the
# status line can show when it wants attention.
#
#   agent-attention.sh blocked   agent waits for you (permission, question)
#   agent-attention.sh done      agent finished its turn
#   agent-attention.sh clear     agent is working again / you answered
#
# Meant to be called from agent hooks: relies on $TMUX_PANE and never fails.

[ -n "$TMUX_PANE" ] || exit 0
command -v tmux >/dev/null 2>&1 || exit 0

case "$1" in
  blocked|done)
    # Nothing to announce when you are already looking at the window
    watching=$(tmux display-message -p -t "$TMUX_PANE" \
      '#{&&:#{window_active},#{session_attached}}' 2>/dev/null)
    [ "$watching" = 1 ] && exit 0

    tmux set-option -w -t "$TMUX_PANE" @agent "$1" 2>/dev/null
    ;;
  clear)
    tmux set-option -w -u -t "$TMUX_PANE" @agent 2>/dev/null
    ;;
esac

exit 0
