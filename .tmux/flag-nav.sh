#!/bin/sh
# Jump to the next/prev window of a kind, wrapping around.
#
#   flag-nav.sh next|prev [KIND]
#
#   flagged   marked by hand (@flagged)
#   blocked, done, working, background, shell
#             what the dot on the tab shows (@state in .tmux.conf)
#   mate      the session that coordinates the others (@mate), in any state
#   urgent    another blocked window or, when there is none, Mate's, in any
#             state: the others that are done are for Mate to look at
#
# Without a kind: every window that wants you, which is flagged, blocked or done.

dir=${1:-next}
kind=${2:-}

current=$(tmux display-message -p '#{window_index}')

case $kind in
  flagged) wanted='#{@flagged}' ;;
  blocked|done|working|background|shell) wanted="#{==:#{E:@state},$kind}" ;;
  mate) wanted='#{?#{P:#{@mate}},1,}' ;;
  urgent) wanted="#{?#{!=:#{window_index},$current},#{?#{==:#{E:@state},blocked},blocked,#{?#{P:#{@mate}},mate,}},}" ;;
  *) wanted='#{||:#{@flagged},#{m/r:^(blocked|done)$,#{E:@state}}}' ;;
esac

windows=$(tmux list-windows -F "#{window_index} $wanted")

# those VALUE: the windows for which tmux answered VALUE
those() { echo "$windows" | awk -v value="$1" '$2 == value { print $1 }'; }

if [ "$kind" = urgent ]; then
  found=$(those blocked)
  [ -z "$found" ] && found=$(those mate)
else
  found=$(those 1)
fi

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
