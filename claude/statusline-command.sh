#!/bin/bash
# Claude Code status line, in Solarized colours like tmux and Vim:
#
#   dotfiles › .tmux  ⎇ master +1 ~2 ?1 ↑1      Opus 5.5 · Concise  ━━━━━━━━━━ 15%  7d 43% -18% (2d16h)
#   dotfiles › .tmux  ⎇ master +1 ~2 ?1 ↑1   glm-5.4[1m] · Concise  ━━━━━━━━━━ 15%  Z.ai 5h 12% (4h)  7d 30% +5% (5d6h)
#
# Left the folder and git state, right the model, the context used and the
# weekly limit used, how far that is from an even use and the time left until it
# resets, or on Z.ai its 5-hour and weekly plan windows. Claude Code sends the
# session as JSON on stdin.

# Character counts below must see ━ as one character, not three bytes
export LC_ALL=en_US.UTF-8

input=$(cat)

# One jq call for every field: each one costs a process, and this runs on every
# render. The unit separator keeps empty fields apart, and spaces in a path
# whole. Control characters go, that one included, as a folder's name can hold
# them, and percentages have to be numbers: bash would run what it finds in them
IFS=$'\37' read -r model current_dir project_dir output_style context_used weekly_used weekly_resets vim_mode agent session_id session_name transcript <<< "$(jq -r '
  [.model.display_name, .workspace.current_dir, .workspace.project_dir, .output_style.name,
   (.context_window.used_percentage, .rate_limits.seven_day.used_percentage, .rate_limits.seven_day.resets_at
    | if type == "number" then floor else null end),
   .vim.mode, .agent.name,
   .session_id, .session_name, .transcript_path]
  | map(. // "" | tostring | gsub("[\u0000-\u001f\u007f]"; "")) | join("\u001f")' <<< "$input")"

# Name the tmux window after the session as soon as it is renamed: /rename
# fires no hook, but runs this again. session_name also holds the titles
# Claude Code makes up, so agent-title.sh checks the transcript for a name you
# gave. Only when the session's name or the window's changed since the last
# time, so a window that lost its name gets it back, and in the background
if [[ -n $TMUX_PANE && -n $session_id ]]; then
  IFS=$'\37' read -r agent_name seen mate <<< \
    "$(tmux display-message -p -t "$TMUX_PANE" $'#{@agent-name}\37#{@claude-names}\37#{@mate}' 2> /dev/null)"
  names="$session_id $session_name|$agent_name"

  if [[ $seen != "$names" ]]; then
    tmux set-option -p -t "$TMUX_PANE" @claude-names "$names" 2> /dev/null
    jq -n --arg transcript "$transcript" '{transcript_path: $transcript}' |
      ~/.tmux/agent-title.sh hook > /dev/null 2>&1 &
  fi

  # Mate, the session that coordinates the others, is the one opened in
  # ~/git/mate, as for git-guard.sh: tmux gives it a colour and keys
  if [[ $project_dir == "$HOME/git/mate" ]]; then
    [[ -n $mate ]] || tmux set-option -p -t "$TMUX_PANE" @mate 1 2> /dev/null
  elif [[ -n $mate ]]; then
    tmux set-option -p -u -t "$TMUX_PANE" @mate 2> /dev/null
  fi

  # Correct the window's mark for what no hook tells, a moment later, once the
  # session's status is noted
  (sleep 1; ~/.tmux/agent-attention.sh settle "$session_id") > /dev/null 2>&1 &
fi

# Solarized, as 24-bit colours
rgb() {
  printf '\033[38;2;%d;%d;%dm' "0x${1:0:2}" "0x${1:2:2}" "0x${1:4:2}"
}

base01=$(rgb 586e75) base0=$(rgb 839496) base1=$(rgb 93a1a1)
yellow=$(rgb b58900) orange=$(rgb cb4b16) red=$(rgb dc322f)
magenta=$(rgb d33682) violet=$(rgb 6c71c4) blue=$(rgb 268bd2)
cyan=$(rgb 2aa198) green=$(rgb 859900)
bold=$'\033[1m' reset=$'\033[0m'

separator="${base01} · ${reset}"

# Colour for a percentage used: calm, then a warning, then alarming
level() {
  if (( $1 >= 80 )); then
    printf '%s' "$red"
  elif (( $1 >= 60 )); then
    printf '%s' "$orange"
  elif (( $1 >= 40 )); then
    printf '%s' "$yellow"
  else
    printf '%s' "$green"
  fi
}

# Folder: the project in bold, then where you are inside it, dimmed
if [[ $current_dir == "$project_dir"/* ]]; then
  left="${bold}${cyan}$(basename "$project_dir")${reset}${base01} › ${reset}${base0}${current_dir#"$project_dir"/}${reset}"
else
  left="${bold}${cyan}$(basename "$current_dir")${reset}"
fi

# Git, from a single status call: branch (or commit when detached), what is
# staged (+), modified (~), untracked (?) or in conflict (!), and the commits
# ahead (↑) and behind (↓) the upstream
if status=$(cd -- "$current_dir" 2>/dev/null && ~/.dotfiles/bin/git-safe status --porcelain=v2 --branch 2>/dev/null); then
  branch='' commit='' ahead=0 behind=0
  staged=0 modified=0 untracked=0 conflicts=0

  while read -r kind key value rest; do
    case $kind in
      '#')
        case $key in
          branch.head) branch=$value ;;
          branch.oid) commit=${value:0:7} ;;
          branch.ab) ahead=${value#+} behind=${rest#-} ;;
        esac
        ;;
      1 | 2)
        [[ ${key:0:1} != . ]] && (( staged++ ))
        [[ ${key:1:1} != . ]] && (( modified++ ))
        ;;
      u) (( conflicts++ )) ;;
      '?') (( untracked++ )) ;;
    esac
  done <<< "$status"

  if [[ $branch == '(detached)' ]]; then
    left+="  ${orange}⎇ ${commit}${reset}"
  else
    left+="  ${blue}⎇ ${bold}${branch}${reset}"
  fi

  changes=
  (( conflicts > 0 )) && changes+=" ${red}!${conflicts}"
  (( staged > 0 )) && changes+=" ${green}+${staged}"
  (( modified > 0 )) && changes+=" ${yellow}~${modified}"
  (( untracked > 0 )) && changes+=" ${base01}?${untracked}"
  left+="${changes:-" ${green}✓"}${reset}"

  (( ahead > 0 )) && left+=" ${green}↑${ahead}${reset}"
  (( behind > 0 )) && left+=" ${red}↓${behind}${reset}"
fi

# Model, then the output style when it is not the default one
right="${base1}${model}${reset}"
[[ -n $output_style && $output_style != default ]] && right+="${separator}${violet}${output_style}${reset}"

# A line of ten steps, the used part coloured and the rest dimmed. Box drawing
# characters, which every coding font has and draws one column wide
bar() {
  local filled=$(( ($1 + 5) / 10 ))
  (( filled > 10 )) && filled=10

  local used_part rest_part
  printf -v used_part '%*s' "$filled" ''
  printf -v rest_part '%*s' $(( 10 - filled )) ''
  printf '%s%s%s%s' "$(level "$1")" "${used_part// /━}" "$base01" "${rest_part// /━}"
}

# Context used
if [[ -n $context_used ]]; then
  right+="  $(bar "$context_used") $(level "$context_used")${context_used}%${reset}"
fi

# Minutes as 35m, 4h, 4h12m, 2d or 2d5h
span() {
  if (( $1 < 60 )); then printf '%sm' "$1"
  elif (( $1 < 1440 && $1 % 60 == 0 )); then printf '%sh' "$(( $1 / 60 ))"
  elif (( $1 < 1440 )); then printf '%sh%sm' "$(( $1 / 60 ))" "$(( $1 % 60 ))"
  elif (( $1 % 1440 < 60 )); then printf '%sd' "$(( $1 / 1440 ))"
  else printf '%sd%sh' "$(( $1 / 1440 ))" "$(( $1 % 1440 / 60 ))"
  fi
}

# countdown TIME NOW COLOUR: the time left, in seconds since 1970. Nothing once past
countdown() {
  (( $1 > $2 )) && printf ' %s(%s)%s' "$3" "$(span $(( ($1 - $2 + 59) / 60 )))" "$reset"
}

# week USED RESETS NOW: the percentage of the week used, how many points it is
# off an even use, the same share of both, and the time left. Even or behind is
# calm, ahead by up to a day's share is a warning, and by more is alarming. The
# colour is of the number shown, so that both tell the same
week() {
  local week=604800 left=$(( ${2:-0} - $3 )) elapsed off colour=$green
  printf '  %s7d %s%s%%%s' "$base01" "$(level "$1")" "$1" "$reset"
  (( left > 0 )) || return

  elapsed=$(( left < week ? week - left : 0 ))
  # Rounded: the hundred keeps it positive, as bash cuts towards zero
  off=$(( ((100 + $1) * week - elapsed * 100 + week / 2) / week - 100 ))

  if (( off * 7 > 100 )); then
    colour=$red
  elif (( off > 0 )); then
    colour=$yellow
  fi

  (( off > 0 )) && off=+$off
  printf ' %s%s%%%s%s' "$colour" "$off" "$reset" "$(countdown "$2" "$3" "$colour")"
}

# Weekly limit used, each account with its own week
[[ -n $weekly_used ]] && right+=$(week "$weekly_used" "$weekly_resets" "$(date +%s)")

# Z.ai plan usage, its 5-hour and weekly windows. Z.ai sends no limits with its
# responses, so they come from its usage monitor, too slow to wait for on every
# render: a background fetch refreshes a cache at most once a minute, and up to
# an hour old, the cache is shown. Its line: when a fetch was last attempted,
# when usage last arrived, the two percentages, when the two windows reset
zai_store() {
  printf '%s\n' "$*" > "$zai_cache.$$" && mv -f "$zai_cache.$$" "$zai_cache"
}

zai_refresh() {
  # The key on stdin: anyone can see a command's arguments
  windows=$(printf 'Authorization: %s\n' "$ZAI_API_KEY" |
    curl -sS --max-time 10 -H @- -H "Accept-Language: en-US,en" \
    https://api.z.ai/api/monitor/usage/quota/limit |
    jq -r 'select(.success) | .data.limits as $all
      | ($all | map(select(.type == "CREDIT_LIMIT"))) as $credits
      | (if ($credits | length) > 0 then $credits else $all end)
      | map(select([.usage, .currentValue, .remaining, .percentage] | all(type == "number")))
      | sort_by(.usage) | select(length >= 2)
      | "\(.[0].percentage | floor) \(.[1].percentage | floor) \(((.[0].nextResetTime // 0) / 1000 | floor)) \(((.[1].nextResetTime // 0) / 1000 | floor))"')

  [[ $windows =~ ^[0-9]+[[:space:]][0-9]+[[:space:]][0-9]+[[:space:]][0-9]+$ ]] || return
  read -r five week resets week_resets <<< "$windows"
  zai_store "$1" "$(date +%s)" "$five" "$week" "$resets" "$week_resets"
}

if [[ -z $weekly_used && $ANTHROPIC_BASE_URL == *://api.z.ai/* && -n $ZAI_API_KEY ]]; then
  zai_cache=$HOME/Library/Caches/claude/zai-quota
  [[ -d $HOME/Library ]] || zai_cache=${XDG_CACHE_HOME:-$HOME/.cache}/claude/zai-quota

  attempted=0 fetched=0 five='' week='' resets=0 week_resets=0
  [[ -r $zai_cache ]] && read -r attempted fetched five week resets week_resets < "$zai_cache"
  [[ $attempted$fetched$five$week$resets$week_resets =~ ^[0-9]*$ ]] || attempted=0 fetched=0 five='' week='' resets=0 week_resets=0
  now=$(date +%s)

  # The stamp keeps concurrent renders from each starting a fetch
  if (( now - attempted >= 60 )); then
    mkdir -p "${zai_cache%/*}"
    zai_store "$now" "$fetched" "$five" "$week" "$resets" "$week_resets"
    zai_refresh "$now" > /dev/null 2>&1 < /dev/null &
  fi

  if [[ -n $five && -n $week ]] && (( now - fetched < 3600 )); then
    right+="  ${base01}Z.ai${reset} 5h $(level "$five")${five}%${reset}$(countdown "$resets" "$now" "$base01")$(week "$week" "$week_resets" "$now")"
  fi
fi

if [[ -n $vim_mode ]]; then
  if [[ $vim_mode == INSERT ]]; then
    right+="  ${green}INSERT${reset}"
  else
    right+="  ${blue}NORMAL${reset}"
  fi
fi

[[ -n $agent ]] && right+="  ${magenta}@${agent}${reset}"

# Right-align: pad by the width the text takes, without its colour codes. Every
# code added above is ESC[..m, so each one ends at the next m
plain() {
  local out='' rest=$1

  while [[ $rest == *$'\033'* ]]; do
    out+="${rest%%$'\033'*}"
    rest=${rest#*$'\033'}
    rest=${rest#*m}
  done

  printf '%s' "${out}${rest}"
}

left_plain=$(plain "$left")
right_plain=$(plain "$right")
# Claude Code sets COLUMNS each time it runs the script, which has no terminal
width=${COLUMNS:-$(tput cols 2>/dev/null || echo 120)}
# Claude Code always draws the line two columns in from each side
padding=$(( width - ${#left_plain} - ${#right_plain} - 4 ))
(( padding < 2 )) && padding=2

printf '%s%*s%s\n' "$left" "$padding" '' "$right"
