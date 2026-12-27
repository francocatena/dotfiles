#!/bin/sh
# Jump to the next/prev window of a kind, wrapping around.
#
#   flag-nav.sh next|prev [KIND]
#
#   flagged   marked by hand (@flagged)
#   blocked, done, working, background, shell
#             what the dot on the tab shows (@state in .tmux.conf)
#   mate      the session that coordinates the others (@mate), in any state
#   urgent    from a blocked window, the next blocked one and after the last
#             Mate's, in any state; from any other, the first blocked one or,
#             when there is none, Mate's. As they stay blocked until you answer,
#             this goes through all of them and does not get stuck. The others
#             that are done are for Mate to look at
#
# Without a kind: every window that wants you, which is flagged, blocked or done.

dir=${1:-next}
kind=${2:-}

current=$(tmux display-message -p '#{window_index}')

case $kind in
  flagged) wanted='#{@flagged}' ;;
  blocked|done|working|background|shell) wanted="#{==:#{E:@state},$kind}" ;;
  mate) wanted='#{?#{P:#{@mate}},1,}' ;;
  urgent) wanted='#{?#{==:#{E:@state},blocked},blocked,#{?#{P:#{@mate}},mate,}}' ;;
  *) wanted='#{||:#{@flagged},#{m/r:^(blocked|done)$,#{E:@state}}}' ;;
esac

windows=$(tmux list-windows -F "#{window_index} $wanted")

# those VALUE: the windows for which tmux answered VALUE, in the direction to go
those() {
  echo "$windows" | awk -v value="$1" '$2 == value { print $1 }' |
    if [ "$dir" = prev ]; then sort -rn; else sort -n; fi
}

# The first of the windows on stdin that comes after this one
beyond() {
  if [ "$dir" = prev ]; then
    awk -v c="$current" '$1 < c { print; exit }'
  else
    awk -v c="$current" '$1 > c { print; exit }'
  fi
}

if [ "$kind" = urgent ]; then
  blocked=$(those blocked)
  target=

  if echo "$blocked" | grep -qx "$current"; then
    target=$(echo "$blocked" | beyond)
    [ -z "$target" ] && target=$(those mate | head -1)
  fi

  # From elsewhere, or around the end when Mate is one of the blocked, or gone
  [ -z "$target" ] && target=$({ echo "$blocked"; those mate; } | grep . | head -1)
  [ "$target" = "$current" ] && target=
else
  found=$(those 1)
  target=$(echo "$found" | beyond)
  [ -z "$target" ] && target=$(echo "$found" | head -1)
fi

if [ -z "$target" ]; then
  tmux display-message "No ${kind:-flagged} windows"
  exit 0
fi

tmux select-window -t ":$target"
