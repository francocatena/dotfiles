#!/bin/sh
# Tests for claude/settings.json: what it runs is there, and git's history is
# out of reach

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

settings=$root/claude/settings.json
ln -s "$root/.tmux" "$home/.tmux"
ln -s "$root/claude" "$home/.claude"

for command in $(jq -r '[.hooks[][].hooks[].command, .statusLine.command]
  | map([scan("~/[^ ]+")][0] // empty) | unique[]' "$settings"); do
  expect_text yes "$([ -r "$home/${command#\~/}" ] && echo yes)" "$command is there"
done

for event in UserPromptSubmit PreToolUse PermissionRequest PostToolUse PostToolUseFailure \
  Notification SubagentStop Stop StopFailure Interrupt SessionEnd; do
  expect_match '*agent-attention.sh*' \
    "$(jq -r --arg event "$event" '.hooks[$event][]?.hooks[].command' "$settings")" "$event moves the dot"
done

for action in add checkout cherry-pick commit merge push rebase reset restore revert rm switch; do
  expect_text true "$(jq --arg action "$action" '.permissions.deny
    | (index("Bash(git \($action) *)") and index("Bash(git -C * \($action) *)")) != null' "$settings")" "git $action is denied"
done

report
