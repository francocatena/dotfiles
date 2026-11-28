#!/bin/sh
# Jump to the next/prev flagged window (@flagged, or one where an agent wants
# attention, see @agent), wrapping around

dir=${1:-next}
current=$(tmux display-message -p '#{window_index}')
flagged=$(tmux list-windows -F '#{window_index} #{||:#{@flagged},#{&&:#{@agent},#{!=:#{@agent},working}}}' | awk '$2 == 1 { print $1 }')

if [ -z "$flagged" ]; then
  tmux display-message 'No flagged windows'
  exit 0
fi

if [ "$dir" = prev ]; then
  flagged=$(echo "$flagged" | sort -rn)
  target=$(echo "$flagged" | awk -v c="$current" '$1 < c { print; exit }')
else
  target=$(echo "$flagged" | awk -v c="$current" '$1 > c { print; exit }')
fi

[ -z "$target" ] && target=$(echo "$flagged" | head -1)

tmux select-window -t ":$target"
