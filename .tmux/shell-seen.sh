#!/bin/sh
# Once you look at a window, take note on its panes (marked by the fcatena zsh
# plugin): a command that finished unseen is cleared, and a running one counts
# as seen, so a server left running stops pulsing on the tab.
#
#   shell-seen.sh WINDOW

tmux list-panes -t "$1" -F '#{pane_id} #{@shell}' 2> /dev/null |
  while read -r pane state; do
    case $state in
      "done") tmux set-option -p -u -t "$pane" @shell 2> /dev/null ;;
      working) tmux set-option -p -t "$pane" @shell seen 2> /dev/null ;;
    esac
  done

exit 0
