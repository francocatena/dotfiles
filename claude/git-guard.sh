#!/bin/sh
# Claude Code hook, before each command: git add, commit and push are only for
# the Master session (the one opened in ~/git/master), and even there nothing
# that forces, deletes, tags or stages everything at once. The rest of what
# writes to git is denied for all in settings.json.
#
# Exit code 2 blocks the command. The hook in settings.json turns any failure of
# this script into one, so a broken guard blocks instead of letting through.
# It keeps an agent from slipping, not one set on getting around it.

verdict=$(jq -r --arg master "$HOME/git/master" --arg project "${CLAUDE_PROJECT_DIR:-}" '
  "(?:^|[;&|(){}`\n!]|-l?c\\s+[\"\u0027]|\\b(?:then|do|else|command|exec|env|time|sudo|nohup|xargs|eval)\\s)\\s*(?:\\w+=\\S*\\s+)*" as $start
  | "(?:\\S*/)?git(?:\\s+(?:-C|-c|--git-dir|--work-tree)\\s+(?:\"[^\"]*\"|\u0027[^\u0027]*\u0027|\\S+)|\\s+-\\S+)*\\s+" as $git
  | "(?<verb>add|stage|commit|push)(?<rest>(?=[\\s;&|)`\"\u0027]|$)[^;&|)\n]*)" as $write
  | [(.tool_input.command // "") | gsub("\\\\\n"; " ") | match($start + $git + $write; "g")
     | .captures | map({(.name): .string}) | add] as $writes
  | if ($writes | length) == 0 then "allow"
    elif $project != $master then "git add, commit and push are for Franco: suggest the commands instead"
    elif any($writes[]; .verb == "push" and (.rest | test("\\s[\"\u0027]?(?:-[a-zA-Z]*[fd]|--(?:force|delete|mirror|prune|tags|follow-tags|all|branches)|\\+|:|tag\\s|\\S*refs/tags|v?\\d+\\.\\d)")))
      then "Master never forces, deletes or pushes tags"
    elif any($writes[]; (.verb == "add" or .verb == "stage") and (.rest | test("\\s[\"\u0027]?(?:-[a-zA-Z]*[Af]|--(?:all|force)|\\.{1,2}/?(?:[\\s\"\u0027]|$)|:|\\*)")))
      then "Master names each file it stages: untracked files may be private"
    else "allow"
    end') || exit 2

[ "$verdict" = allow ] && exit 0

echo "$verdict" >&2
exit 2
