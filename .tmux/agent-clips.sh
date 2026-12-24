#!/bin/sh
# Offer what an AI agent (Claude Code, OpenCode) gives you to copy: the code
# blocks and links of its last message. Tested by test/agent-clips.sh.
#
#   agent-clips.sh save              keep those of the message on stdin
#   agent-clips.sh save hook         the same, from a Claude Code Stop hook
#   agent-clips.sh menu PANE CLIENT  choose one of the pane's, or of its
#                                    window's when the pane has none
#   agent-clips.sh copy CLIP CLIENT  move one to the clipboard: it leaves the menu
#
# They live in tmux buffers named clip-PANE-NUMBER, so agents don't step on
# each other, and prefix-p never pastes them unasked. A message with nothing to
# copy leaves the earlier ones. tmux hands the clipboard to the terminal (OSC
# 52), so it works the same on macOS, on Linux and over ssh.
#
# "save" relies on $TMUX_PANE and never fails.

command -v tmux >/dev/null 2>&1 || exit 0

# One for each item of a menu, without those that move around in it or close it
keys=123456789abcdef

# Store what a Markdown message has to copy and print how many there were
store() {
  LC_ALL=C awk -v prefix="clip-$1-" -v max="${#keys}" '
    function add(text) {
      if (text !~ /[^ \t\n]/ || text in seen || count == max) return
      seen[text] = 1
      clips[++count] = text
    }

    # The punctuation of the sentence around a link is not part of it
    function trim(url,   last, opened, closed) {
      while (1) {
        last = substr(url, length(url))
        opened = url; closed = url
        if (index(".,;:!?*\047", last) ||
            (last == ")" && gsub(/\)/, "", closed) > gsub(/\(/, "", opened)))
          url = substr(url, 1, length(url) - 1)
        else
          return url
      }
    }

    function add_links(text) {
      while (match(text, /https?:\/\/[A-Za-z0-9_~:\/?#@!$&\047()*+,;=%.-]+/)) {
        add(trim(substr(text, RSTART, RLENGTH)))
        text = substr(text, RSTART + RLENGTH)
      }
    }

    { sub(/\r$/, "") }

    fence == "" {
      if (match($0, /^[ \t]*(```+|~~~+)/)) {
        rest = substr($0, RLENGTH + 1)
        fence = substr($0, 1, RLENGTH)
        indent = match(fence, /[`~]/) - 1
        fence = substr(fence, indent + 1)
        body = ""; lines = 0

        # Backticks after the opening ones: code within a line, not a block
        if (fence !~ /`/ || rest !~ /`/) next
        fence = ""
      }
      add_links($0)
      next
    }

    {
      line = $0
      gsub(/^[ \t]+|[ \t]+$/, "", line)
      if (index(line, fence) == 1 && (line ~ /^`+$/ || line ~ /^~+$/)) {
        add(body)
        fence = ""
        next
      }

      # A block within a list is indented as a whole
      line = $0
      for (i = 0; i < indent && line ~ /^[ \t]/; i++) line = substr(line, 2)
      body = body (lines++ ? "\n" : "") line
    }

    END {
      if (fence != "") add(body)
      for (i = 1; i <= count; i++) {
        command = "tmux load-buffer -b " prefix i " -"
        printf "%s", clips[i] | command
        close(command)
      }
      print count + 0
    }'
}

# Drop those left from a longer list, and the ones of panes that are gone
prune() {
  panes=" $(tmux list-panes -a -F '#{pane_id}' | tr -d % | tr '\n' ' ')"

  tmux list-buffers -F '#{buffer_name}' | while IFS=- read -r kind pane number; do
    [ "$kind" = clip ] || continue

    case $panes in
      *" $pane "*) [ "$pane" = "$1" ] && [ "$number" -gt "$2" ] || continue ;;
    esac
    tmux delete-buffer -b "clip-$pane-$number"
  done
}

save() {
  [ -n "${TMUX_PANE:-}" ] || return
  pane=${TMUX_PANE#%}

  if [ "${1:-}" = hook ]; then
    command -v jq >/dev/null 2>&1 || return
    count=$(jq -r '.last_assistant_message // empty' | store "$pane")
  else
    count=$(store "$pane")
  fi

  [ "${count:-0}" -eq 0 ] || prune "$pane" "$count"
}

# How a clip looks in the menu: its first line, cut at 70 bytes but never
# within a character. tmux reads "#" twice there, hence four of them for one, or
# two before a "[", which the first time is left alone
label() {
  tmux show-buffer -b "$1" | LC_ALL=C awk '
    text == "" && /[^ \t]/ { text = $0 }
    END {
      gsub(/[\001-\037\177]/, " ", text)
      sub(/^ +/, "", text)
      if (length(text) > 70) {
        text = substr(text, 1, 70)
        sub(/[\300-\377]?[\200-\277]*$/, "", text)
        text = text "…"
      }
      while (match(text, /#+/)) {
        run = substr(text, RSTART, RLENGTH)
        shown = shown substr(text, 1, RSTART - 1) run run
        text = substr(text, RSTART + RLENGTH)
        if (text !~ /^\[/) shown = shown run run
      }
      print shown text (NR > 1 ? " (" NR " lines)" : "")
    }'
}

clips_of() {
  tmux list-buffers -F '#{buffer_name}' | grep "^clip-${1#%}-" | sort -t - -k 3n
}

menu() {
  pane=$1
  client=$2
  panes=$pane
  [ -n "$(clips_of "$pane")" ] || panes=$(tmux list-panes -t "$pane" -F '#{pane_id}')

  set --
  left=$keys

  for from in $panes; do
    clips=$(clips_of "$from")
    [ -n "$clips" ] && [ "$#" -gt 0 ] && [ -n "$left" ] && set -- "$@" ''

    for clip in $clips; do
      [ -n "$left" ] || break
      rest=${left#?}

      # The style does nothing: it is there as a leading "-" would disable it
      set -- "$@" "#[default]$(label "$clip")" "${left%"$rest"}" \
        "run-shell -b \"~/.tmux/agent-clips.sh copy $clip '$client'\""
      left=$rest
    done
  done

  if [ "$#" -eq 0 ]; then
    tmux display-message -c "$client" 'Nothing to copy here'
  else
    tmux display-menu -c "$client" -t "$pane" -x P -y P -T ' Copy ' "$@"
  fi
}

copy() {
  tmux show-buffer -b "$1" | tmux load-buffer -w -t "$2" - &&
    tmux delete-buffer -b "$1" &&
    tmux display-message -c "$2" 'Copied'
}

case ${1:-} in
  save) save "${2:-}" 2>/dev/null ;;
  menu) menu "$2" "$3" ;;
  copy) copy "$2" "$3" ;;
esac

exit 0
