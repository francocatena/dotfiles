#!/bin/sh
# Name the tmux window an AI agent (Claude Code, OpenCode) runs in after its
# session, while the session has a name. Long names are cut at 32 characters.
#
#   agent-title.sh NAME   name the window NAME
#   agent-title.sh        give the window its automatic name back
#   agent-title.sh hook   from a Claude Code hook: the name is the session_title
#                         in its JSON on stdin, set only for sessions named with
#                         --name or /rename. Only some hooks send it (session
#                         start, prompts); without it the name is read from
#                         the transcript_path given, as the status line does
#                         right after a /rename. Finding none changes
#                         nothing: only a session's end takes the name away
#
# A window you named yourself is left alone. Relies on $TMUX_PANE and never
# fails.

[ -n "${TMUX_PANE:-}" ] || exit 0
command -v tmux >/dev/null 2>&1 || exit 0

if [ "${1:-}" = hook ]; then
  command -v jq >/dev/null 2>&1 || exit 0
  payload=$(cat)
  title=$(printf '%s' "$payload" | jq -r '.session_title // empty' 2>/dev/null)

  # The latest rename, as Claude Code records it
  if [ -z "$title" ]; then
    transcript=$(printf '%s' "$payload" | jq -r '.transcript_path // empty' 2>/dev/null)
    [ -f "$transcript" ] &&
      title=$(grep -F '"type":"custom-title"' "$transcript" | tail -n 1 |
        jq -r '.customTitle // empty' 2>/dev/null)
  fi

  [ -n "$title" ] || exit 0
else
  title=${1:-}
fi

window() {
  tmux display-message -p -t "$TMUX_PANE" "$1" 2>/dev/null
}

# The name this script gave the window, if any, as shown
ours=$(window '#{=/32/…:@agent-name}')
current=$(window '#{window_name}')

if [ -z "$title" ]; then
  [ -n "$ours" ] && [ "$current" = "$ours" ] || exit 0

  tmux set-option -w -u -t "$TMUX_PANE" @agent-name 2>/dev/null
  tmux set-option -w -t "$TMUX_PANE" automatic-rename on 2>/dev/null
  exit 0
fi

# Named by you: renaming turns automatic naming off, and the name is not ours
[ "$(window '#{automatic-rename}')" = 1 ] || [ "$current" = "$ours" ] || exit 0

# Kept whole in the option, so tmux does the cutting, characters not bytes.
# Renaming expands formats: double each #, so one in the name stays as it is
tmux set-option -w -t "$TMUX_PANE" @agent-name "$title" 2>/dev/null
tmux rename-window -t "$TMUX_PANE" -- \
  "$(window '#{=/32/…:@agent-name}' | sed 's/#/##/g')" 2>/dev/null

exit 0
