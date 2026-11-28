#!/bin/sh
# Group the windows whose name contains a text (case insensitive): the first
# match stays where it is and the others move right after it, sorted by name.
#
#   group-windows.sh SESSION [TEXT]
#
# Without TEXT it is read from the @group-query option, so any name can be
# handed over from a tmux prompt without quoting trouble.

session=$1
query=${2-$(tmux show-option -gqv @group-query)}

[ -n "$query" ] || exit 0

tab=$(printf '\t')

matches=$(
  tmux list-windows -t "$session" -F "#{window_id}${tab}#{window_name}" |
    QUERY=$query awk -F "$tab" 'index(tolower($2), tolower(ENVIRON["QUERY"]))'
)
count=$(printf '%s' "$matches" | grep -c .)

if [ "$count" -lt 2 ]; then
  tmux display-message "Nothing to group: $count window(s) match '$query'"
  exit 0
fi

anchor=$(printf '%s\n' "$matches" | head -1 | cut -f 1)
previous=$anchor

printf '%s\n' "$matches" | tail -n +2 | sort -f -t "$tab" -k 2 | cut -f 1 |
  while read -r window; do
    tmux move-window -d -a -s "$window" -t "$previous"
    previous=$window
  done

# Moving leaves gaps in the numbering
tmux move-window -r -t "$session"

tmux display-message "Grouped $count windows matching '$query'"
