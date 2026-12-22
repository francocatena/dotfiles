#!/bin/sh
# Jump to the next/prev window of a kind, wrapping around.
#
#   flag-nav.sh next|prev [flagged|blocked|done|working|background|shell]
#
# flagged are the ones marked by hand (@flagged); the rest are what the dot on
# the tab shows (@state in .tmux.conf). Without a kind: every window that wants
# you, which is flagged, blocked or done.

dir=${1:-next}
kind=${2:-}

case $kind in
  flagged) wanted='#{@flagged}' ;;
  blocked|done|working|background|shell) wanted="#{==:#{E:@state},$kind}" ;;
  *) wanted='#{||:#{@flagged},#{m/r:^(blocked|done)$,#{E:@state}}}' ;;
esac

current=$(tmux display-message -p '#{window_index}')
found=$(tmux list-windows -F "#{window_index} $wanted" | awk '$2 == 1 { print $1 }')

if [ -z "$found" ]; then
  tmux display-message "No ${kind:-flagged} windows"
  exit 0
fi

if [ "$dir" = prev ]; then
  found=$(echo "$found" | sort -rn)
  target=$(echo "$found" | awk -v c="$current" '$1 < c { print; exit }')
else
  target=$(echo "$found" | awk -v c="$current" '$1 > c { print; exit }')
fi

[ -z "$target" ] && target=$(echo "$found" | head -1)

tmux select-window -t ":$target"
