#!/bin/sh
# Bring together the windows whose name contains a text (case insensitive).
# The first match is the anchor, the others follow it sorted by name.
#
#   group-windows.sh group SESSION [TEXT]   move them right after the anchor
#   group-windows.sh join SESSION [TEXT]    move their panes into the anchor,
#                                           side by side
#
# Without TEXT it is read from the @group-query option, so any name can be
# handed over from a tmux prompt without quoting trouble.

action=$1
session=$2
query=${3-$(tmux show-option -gqv @group-query)}

[ -n "$query" ] || exit 0

# Messages are shown with -l, as they are: a name could hold a format, and
# those can run commands
tab=$(printf '\t')

matches=$(
  tmux list-windows -t "$session" -F "#{window_id}${tab}#{window_name}" |
    query=$query awk -F "$tab" 'index(tolower($2), tolower(ENVIRON["query"]))'
)
count=$(printf '%s' "$matches" | grep -c .)

if [ "$count" -lt 2 ]; then
  tmux display-message -l "Nothing to $action: $count window(s) match '$query'"
  exit 0
fi

anchor=$(printf '%s\n' "$matches" | head -1 | cut -f 1)
others=$(printf '%s\n' "$matches" | tail -n +2 | sort -f -t "$tab" -k 2 | cut -f 1)

case $action in
  group)
    previous=$anchor

    for window in $others; do
      tmux move-window -d -a -s "$window" -t "$previous"
      previous=$window
    done

    # Moving leaves gaps in the numbering
    tmux move-window -r -t "$session"

    tmux display-message -l "Grouped $count windows matching '$query'"
    ;;
  join)
    current=$(tmux display-message -p -t "$session" '#{window_id}')
    previous=$(tmux list-panes -t "$anchor" -F '#{pane_id}' | tail -1)

    for window in $others; do
      for pane in $(tmux list-panes -t "$window" -F '#{pane_id}'); do
        if ! tmux join-pane -d -h -s "$pane" -t "$previous"; then
          tmux display-message -l "No room left to join more panes"
          exit 0
        fi

        # Keep them even, so there is room for the next one
        tmux select-layout -t "$anchor" even-horizontal
        previous=$pane
      done
    done

    # Follow the panes when the window you were in is gone
    if printf '%s\n' "$others" | grep -qxF "$current"; then
      tmux select-window -t "$anchor"
    fi

    tmux display-message -l "Joined $count windows matching '$query'"
    ;;
esac
