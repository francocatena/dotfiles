#!/bin/sh
# Claude Code hook, before each command: git add, commit and push are only for
# the Mate session (the one opened in ~/git/mate), and even there nothing
# that forces, deletes, tags or stages everything at once. The rest of what
# writes to git is denied for all in settings.json. A push of this repository,
# which is public, may not skip its hook, which looks for private names.
#
# Exit code 2 blocks the command. The hook in settings.json turns any failure of
# this script into one, so a broken guard blocks instead of letting through.
# It keeps an agent from slipping, not one set on getting around it.

verdict=$(jq -r --arg master "$HOME/git/mate" --arg project "${CLAUDE_PROJECT_DIR:-}" \
  --arg home "$HOME" '
  # A folder as written in a command, from another one
  def up: if test("/[^/]+/\\.\\.(?:/|$)") then sub("/[^/]+/\\.\\.(?=/|$)"; "") | up else . end;
  def folder($from): gsub("[\"\u0027]"; "") | sub("^(?:~|\\$HOME|\\$\\{HOME\\})(?=/|$)"; $home)
    | if startswith("/") then . else $from + "/" + . end | gsub("/\\.?(?=/|$)"; "") | up;
  # The last folder that a text goes into with the option or command given
  def last_folder($into; $from): reduce (match($into + "\\s+(\"[^\"]*\"|\u0027[^\u0027]*\u0027|[^\\s;&|)]+)"; "g")
    | .captures[-1].string) as $to ($from; . as $current | $to | folder($current));
  (.cwd // "") as $cwd |
  "(?:^|[;&|(){}`\n!]|-l?c\\s+[\"\u0027]|\\b(?:then|do|else|command|exec|env|time|sudo|nohup|xargs|eval)\\s)\\s*(?<variables>(?:\\w+=\\S*\\s+)*)" as $start
  | "(?:\\S*/)?git(?<options>(?:\\s+(?:-C|-c|--git-dir|--work-tree|--config-env)\\s+(?:\"[^\"]*\"|\u0027[^\u0027]*\u0027|\\S+)|\\s+-\\S+)*)\\s+" as $git
  | "(?<verb>add|stage|commit|push)(?<rest>(?=[\\s;&|)`\"\u0027]|$)[^;&|)\n]*)" as $write
  | [(.tool_input.command // "") | gsub("\\\\\n"; " ") | . as $command | match($start + $git + $write; "g")
     | (.captures | map(select(.name) | {(.name): .string}) | add) + {before: $command[:.offset]}] as $writes
  | if ($writes | length) == 0 then "allow"
    elif $project != $master then "git add, commit and push are for Franco: suggest the commands instead"
    elif any($writes[]; .verb == "push" and (.rest | test("\\s[\"\u0027]?(?:-[a-zA-Z]*[fd]|--(?:force|delete|mirror|prune|tags|follow-tags|all|branches)|\\+|:|tag\\s|\\S*refs/tags|v?\\d+\\.\\d)")))
      then "Mate never forces, deletes or pushes tags"
    elif any($writes[]; (.verb == "add" or .verb == "stage") and (.rest | test("\\s[\"\u0027]?(?:-[a-zA-Z]*[Af]|--(?:all|force)|\\.{1,2}/?(?:[\\s\"\u0027]|$)|:|\\*)")))
      then "Mate names each file it stages: untracked files may be private"
    elif any($writes[]; .verb == "push"
        and ((.rest | test("\\s[\"\u0027]?--no-veri")) or (.variables + .options | test("core\\.hookspath|GIT_CONFIG"; "i")))
        and (.options as $options | .before | last_folder("(?:^|[;&|({\\n]|\\b(?:then|do|else)\\s)\\s*cd"; $cwd) as $here
          | $options | last_folder("(?:^|\\s)-C"; $here) + "/" | startswith($home + "/.dotfiles/")))
      then "The dotfiles are public: a push may not skip their hook, which looks for private names"
    else "allow"
    end') || exit 2

[ "$verdict" = allow ] && exit 0

echo "$verdict" >&2
exit 2
