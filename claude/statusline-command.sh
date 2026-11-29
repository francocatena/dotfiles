#!/bin/bash

input=$(cat)

model_name=$(echo "$input" | jq -r '.model.display_name')
current_dir=$(echo "$input" | jq -r '.workspace.current_dir')
project_dir=$(echo "$input" | jq -r '.workspace.project_dir')
output_style=$(echo "$input" | jq -r '.output_style.name // "default"')
remaining_pct=$(echo "$input" | jq -r '.context_window.remaining_percentage // empty')
vim_mode=$(echo "$input" | jq -r '.vim.mode // empty')
agent_name=$(echo "$input" | jq -r '.agent.name // empty')

# Relative path from project root
project_name=$(basename "$project_dir")
if [[ "$current_dir" == "$project_dir" ]]; then
    rel_path="$project_name"
elif [[ "$current_dir" == "$project_dir"/* ]]; then
    rel_path="$project_name/${current_dir#"$project_dir"/}"
else
    rel_path=$(basename "$current_dir")
fi

# Git info
git_info=""
if git -C "$current_dir" rev-parse --git-dir > /dev/null 2>&1; then
    branch=$(git -C "$current_dir" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null || git -C "$current_dir" --no-optional-locks rev-parse --short HEAD 2>/dev/null)

    if ! git -C "$current_dir" --no-optional-locks diff --quiet 2>/dev/null || \
       ! git -C "$current_dir" --no-optional-locks diff --cached --quiet 2>/dev/null; then
        git_status="✗"
    else
        git_status="✓"
    fi

    ahead_behind=$(git -C "$current_dir" --no-optional-locks rev-list --left-right --count 'HEAD...@{upstream}' 2>/dev/null || echo "0	0")
    ahead=$(echo "$ahead_behind" | cut -f1)
    behind=$(echo "$ahead_behind" | cut -f2)

    sync_info=""
    [[ "$ahead" -gt 0 ]] && sync_info="↑$ahead"
    [[ "$behind" -gt 0 ]] && sync_info="${sync_info}↓$behind"

    git_info=$(printf " \033[1;34m⎇ %s\033[0m \033[0;33m%s\033[0m%s" "$branch" "$git_status" "${sync_info:+ $sync_info}")
fi

# Context window indicator
context_info=""
if [[ -n "$remaining_pct" ]]; then
    remaining_int=${remaining_pct%.*}
    if [[ $remaining_int -gt 75 ]]; then
        context_color="\033[0;32m"; context_icon="●"
    elif [[ $remaining_int -gt 40 ]]; then
        context_color="\033[0;33m"; context_icon="◐"
    elif [[ $remaining_int -gt 20 ]]; then
        context_color="\033[0;31m"; context_icon="◑"
    else
        context_color="\033[1;31m"; context_icon="○"
    fi
    context_info=$(printf " ${context_color}%s %.0f%%\033[0m" "$context_icon" "$remaining_pct")
fi

# Vim mode
vim_info=""
if [[ -n "$vim_mode" ]]; then
    if [[ "$vim_mode" == "INSERT" ]]; then
        vim_info=$(printf " \033[0;32m[INSERT]\033[0m")
    else
        vim_info=$(printf " \033[0;36m[NORMAL]\033[0m")
    fi
fi

# Agent name
agent_info=""
if [[ -n "$agent_name" ]]; then
    agent_info=$(printf " \033[0;35m[agent:%s]\033[0m" "$agent_name")
fi

# Left: directory + git
left_side=$(printf "\033[1;36m%s\033[0m%s" "$rel_path" "$git_info")

# Right: model + style + context + vim + agent
right_side="\033[0;34m${model_name}\033[0m"
[[ "$output_style" != "default" ]] && right_side="${right_side} \033[0;35m[$output_style]\033[0m"
right_side="${right_side}${context_info}${vim_info}${agent_info}"

# Pad to fill terminal width
left_plain=$(echo -e "$left_side" | sed 's/\x1b\[[0-9;]*m//g')
right_plain=$(echo -e "$right_side" | sed 's/\x1b\[[0-9;]*m//g')
terminal_width=$(tput cols 2>/dev/null || echo 120)
padding_width=$((terminal_width - ${#left_plain} - ${#right_plain} - 2))
[[ $padding_width -lt 2 ]] && padding_width=2
padding=$(printf '%*s' "$padding_width" '')

printf "%b%s%b\n" "$left_side" "$padding" "$right_side"
