#!/bin/sh
# Offer what an AI agent (Claude Code, OpenCode) gives you to copy: the code
# blocks and links of its last message. And to see, the files it names: on macOS
# in Quick Look, on Linux with xdg-open. Tested by test/agent-clips.sh.
#
#   agent-clips.sh save              keep those of the message on stdin
#   agent-clips.sh save hook         the same, from a Claude Code Stop hook
#   agent-clips.sh menu PANE CLIENT  choose one of the pane's, or of its
#                                    window's when the pane has none
#   agent-clips.sh copy CLIP CLIENT  move one to the clipboard: it leaves the menu
#   agent-clips.sh see FILE          open one of the files
#   agent-clips.sh see-all PANE...   the images of these, together
#
# They live in tmux buffers named clip-PANE-NUMBER, so agents don't step on
# each other, and prefix-p never pastes them unasked. A message with nothing to
# copy leaves the earlier ones. tmux hands the clipboard to the terminal (OSC
# 52), so it works the same on macOS, on Linux and over ssh.
#
# The files are in buffers as well, file-PANE-NUMBER with the path of one each,
# images first. What an agent writes is never part of a command: the menu only
# has the names of the buffers.
#
# "save" relies on $TMUX_PANE and never fails.

command -v tmux >/dev/null 2>&1 || exit 0

# One for each item of a menu, without those that move around in it or close it
keys=123456789abcdef

nl='
'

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

# What may be a path in a message, one per line: each word, a few of them in a
# row, what is quoted and where links lead, with and without what surrounds it
candidates() {
  LC_ALL=C awk '
    function show(text) {
      if (text == "" || length(text) > 1000 || text in seen || count == 20000) return
      seen[text] = 1
      count++
      print text
    }

    function offer(text,   plain) {
      gsub(/^[ \t]+|[ \t]+$/, "", text)
      show(text)
      plain = text
      gsub(/^[[("\047`*<]+|[])"\047`*>.,;:!?]+$/, "", plain)
      show(plain)
      if (sub(/(:[0-9]+)+$|#L[0-9]+(-L?[0-9]+)?$/, "", plain)) show(plain)
      if (gsub(/\\ |%20/, " ", plain)) show(plain)
    }

    function offer_parts(text, mark,   parts, total, i) {
      total = split(text, parts, mark)
      if (total > 1) for (i = 1; i <= total; i++) offer(parts[i])
    }

    {
      gsub(/\r|\t/, " ")
      gsub(/“|”|«|»/, "\"")
      offer_parts($0, "`")
      offer_parts($0, "\"")
      offer_parts($0, "\047")

      text = $0
      while (at = index(text, "](")) {
        text = substr(text, at + 2)
        link = text
        sub(/\).*/, "", link)
        offer(link)
        link = text
        sub(/\)[^)]*$/, "", link)
        offer(link)
      }

      for (first = 1; first <= NF; first++) {
        words = $first
        if (words ~ /[.\/]/) offer(words)
        for (last = first + 1; last <= NF && last < first + 6; last++) {
          words = words " " $last
          if ($last ~ /[.\/]/) offer(words)
        }
      }
    }'
}

is_image() {
  case $(printf '%s' "$1" | tr '[:upper:]' '[:lower:]') in
    *.png | *.jpg | *.jpeg | *.gif | *.webp | *.svg | *.heic | *.heif | *.avif | *.tif | *.tiff | *.bmp | *.ico | *.icns) ;;
    *) return 1 ;;
  esac
}

# Store the files that the message on stdin names and print how many there were
store_files() {
  here=$(tmux display-message -p -t "%$1" '#{pane_current_path}')
  here=${here%/}
  folder=$here
  images=$nl
  others=$nl
  found=0

  # A name on its own may also be in the last folder that was named
  while IFS= read -r path; do
    case $path in
      file:///*) path=${path#file://} ;;
      [~]/*) path=$HOME/${path#??} ;;
    esac
    while :; do
      case $path in ./*) path=${path#./} ;; *) break ;; esac
    done

    case $path in
      '' | / | //*) continue ;;
      /*) ;;
      *) if [ -e "$here/$path" ]; then path=$here/$path; else path=$folder/$path; fi ;;
    esac

    if [ -d "$path" ]; then
      case $path in "$here" | */. | */..) ;; *) folder=${path%/} ;; esac
    elif [ -f "$path" ] && [ "$found" -lt 60 ]; then
      case $images$others in *"$nl$path$nl"*) continue ;; esac
      found=$((found + 1))
      if is_image "$path"; then images=$images$path$nl; else others=$others$path$nl; fi
    fi
  done <<EOF
$(candidates)
EOF

  number=0
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    number=$((number + 1))
    printf '%s' "$path" | tmux load-buffer -b "file-$1-$number" -
  done <<EOF
$images$others
EOF
  echo "$number"
}

# Drop those left from a longer list, and the ones of panes that are gone
prune() {
  panes=" $(tmux list-panes -a -F '#{pane_id}' | tr -d % | tr '\n' ' ')"

  tmux list-buffers -F '#{buffer_name}' | while IFS=- read -r kind pane number; do
    case $kind in clip | file) ;; *) continue ;; esac

    case $panes in
      *" $pane "*) [ "$kind-$pane" = "$1" ] && [ "$number" -gt "$2" ] || continue ;;
    esac
    tmux delete-buffer -b "$kind-$pane-$number"
  done
}

save() {
  [ -n "${TMUX_PANE:-}" ] || return
  pane=${TMUX_PANE#%}

  if [ "${1:-}" = hook ]; then
    command -v jq >/dev/null 2>&1 || return
    message=$(jq -r '.last_assistant_message // empty')
  else
    message=$(cat)
  fi

  count=$(printf '%s\n' "$message" | store "$pane")
  [ "${count:-0}" -eq 0 ] || prune "clip-$pane" "$count"

  count=$(printf '%s\n' "$message" | store_files "$pane")
  [ "${count:-0}" -eq 0 ] || prune "file-$pane" "$count"
}

# How a clip looks in the menu: its first line, cut at 70 bytes but never
# within a character. Of a file, the end of its path. tmux reads "#" twice there, hence four of them for one, or
# two before a "[", which the first time is left alone
label() {
  tmux show-buffer -b "$1" | LC_ALL=C awk -v kind="${1%%-*}" '
    text == "" && /[^ \t]/ { text = $0 }
    END {
      gsub(/[\001-\037\177]/, " ", text)
      sub(/^ +/, "", text)
      if (kind == "file") {
        home = ENVIRON["HOME"] "/"
        if (index(text, home) == 1) text = "~/" substr(text, length(home) + 1)
        if (length(text) > 70) {
          text = substr(text, length(text) - 69)
          sub(/^[\200-\277]+/, "", text)
          text = "…" text
        }
      } else if (length(text) > 70) {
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

# of KIND PANE: its clips or its files
of() {
  tmux list-buffers -F '#{buffer_name}' | grep "^$1-${2#%}-" | sort -t - -k 3n
}

# Whether files can be seen here. Over ssh to a Linux machine there is nowhere
can_see() {
  if [ "$(uname)" = Darwin ]; then
    command -v qlmanage
  else
    [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && command -v xdg-open
  fi > /dev/null 2>&1
}

# Put the path that a buffer has in $path, if the file is still there and to open
# it is not to run it, as xdg-open may do with a program
visible() {
  path=$(tmux show-buffer -b "$1" 2> /dev/null)
  [ -f "$path" ] || return
  [ "$(uname)" = Darwin ] && return
  case $path in *.desktop) return 1 ;; esac
  [ ! -x "$path" ]
}

menu() {
  pane=$1
  client=$2
  panes=$pane
  kinds=clip
  can_see && kinds='clip file'
  # shellcheck disable=SC2086
  [ -n "$(for kind in $kinds; do of "$kind" "$pane"; done)" ] ||
    panes=$(tmux list-panes -t "$pane" -F '#{pane_id}')

  set --
  left=$keys
  title=Copy
  images=0

  for kind in $kinds; do
    for from in $panes; do
      separate=$#

      for clip in $(of "$kind" "$from"); do
        if [ "$kind" = file ]; then
          visible "$clip" || continue
          is_image "$path" && images=$((images + 1))
        fi
        [ -n "$left" ] || continue
        if [ "$separate" -gt 0 ]; then set -- "$@" ''; separate=0; fi

        do="copy $clip '$client'"
        [ "$kind" = clip ] || { do="see $clip"; title='Copy or see'; }
        rest=${left#?}

        # The style does nothing: it is there as a leading "-" would disable it
        set -- "$@" "#[default]$(label "$clip")" "${left%"$rest"}" \
          "run-shell -b \"~/.tmux/agent-clips.sh $do\""
        left=$rest
      done
    done
  done

  # xdg-open takes one at a time
  if [ "$images" -gt 1 ] && [ "$(uname)" = Darwin ]; then
    title='Copy or see'
    set -- "$@" '' "See the $images images" v \
      "run-shell -b \"~/.tmux/agent-clips.sh see-all $(echo "$panes" | tr -d % | tr '\n' ' ')\""
  fi

  if [ "$#" -eq 0 ]; then
    tmux display-message -c "$client" 'Nothing to copy here'
  else
    tmux display-menu -c "$client" -t "$pane" -x P -y P -T " $title " "$@"
  fi
}

# activate PID: bring an application to the front, once it has started. Without
# one, print that of the application there
activate() {
  osascript -l JavaScript -e '
    ObjC.import("AppKit")
    function run([pid]) {
      if (!pid) return $.NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier
      for (let tries = 0; tries < 50; tries++) {
        const app = $.NSRunningApplication.runningApplicationWithProcessIdentifier(+pid)
        if (!app.isNil() && app.finishedLaunching && app.activateWithOptions(3)) return
        delay(0.1)
      }
    }' "$@" 2> /dev/null
}

# open_files PATH...: Quick Look opens behind, where no key reaches it, and when
# it is closed (space or escape) the Finder would come to the front
open_files() {
  if [ "$(uname)" != Darwin ]; then
    xdg-open "$1" > /dev/null 2>&1
    return
  fi

  before=$(activate)
  qlmanage -p "$@" > /dev/null 2>&1 &
  activate "$!"
  wait "$!"
  [ -z "$before" ] || activate "$before"
}

see() {
  visible "$1" && open_files "$path"
}

see_all() {
  panes=$*
  set --

  for pane in $panes; do
    for file in $(of file "$pane"); do
      visible "$file" && is_image "$path" && set -- "$@" "$path"
    done
  done

  [ "$#" -eq 0 ] || open_files "$@"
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
  see) see "$2" ;;
  see-all) shift; see_all "$@" ;;
esac

exit 0
