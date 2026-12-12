#!/bin/sh
# Clear the marks of commands that finished unseen in a window's panes (set by
# the fcatena zsh plugin), once you look at it.
#
#   shell-seen.sh WINDOW

tmux list-panes -t "$1" -F '#{pane_id} #{@shell}' 2> /dev/null |
  while read -r pane state; do
    [ "$state" = "done" ] && tmux set-option -p -u -t "$pane" @shell 2> /dev/null
  done

exit 0
