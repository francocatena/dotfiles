#!/bin/bash
# Claude Code status line, in Solarized colours like tmux and Vim:
#
#   dotfiles › .tmux  ⎇ master +1 ~2 ?1 ↑1      Opus 5.5 · Concise  ━━━━━━━━━━ 15%  7d 9%
#
# Left the folder and git state, right the model, the context used and the
# weekly limit used. Claude Code sends the session as JSON on stdin.

# Character counts below must see ━ as one character, not three bytes
export LC_ALL=en_US.UTF-8

input=$(cat)

field() {
  jq -r "$1 // empty" <<< "$input"
}

model=$(field .model.display_name)
current_dir=$(field .workspace.current_dir)
project_dir=$(field .workspace.project_dir)
output_style=$(field .output_style.name)
context_used=$(field .context_window.used_percentage)
weekly_used=$(field .rate_limits.seven_day.used_percentage)
vim_mode=$(field .vim.mode)
agent=$(field .agent.name)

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
if status=$(git -C "$current_dir" --no-optional-locks status --porcelain=v2 --branch 2>/dev/null); then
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
  used=${context_used%.*}
  right+="  $(bar "$used") $(level "$used")${used}%${reset}"
fi

# Weekly limit used
if [[ -n $weekly_used ]]; then
  weekly=${weekly_used%.*}
  right+="  ${base01}7d $(level "$weekly")${weekly}%${reset}"
fi

if [[ -n $vim_mode ]]; then
  if [[ $vim_mode == INSERT ]]; then
    right+="  ${green}INSERT${reset}"
  else
    right+="  ${blue}NORMAL${reset}"
  fi
fi

[[ -n $agent ]] && right+="  ${magenta}@${agent}${reset}"

# Right-align: pad by the width the text takes, without its colour codes
shopt -s extglob
plain() {
  printf '%s' "${1//$'\033'\[*([0-9;])m/}"
}

left_plain=$(plain "$left")
right_plain=$(plain "$right")
width=$(tput cols 2>/dev/null || echo 120)
# Claude Code indents the line and keeps a margin, so leave some room
padding=$(( width - ${#left_plain} - ${#right_plain} - 6 ))
(( padding < 2 )) && padding=2

printf '%s%*s%s\n' "$left" "$padding" '' "$right"
