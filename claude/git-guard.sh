#!/bin/sh
# Claude Code hook, before each command: git add, commit and push are only for
# the Mate session (the one opened in ~/git/mate), and even there nothing
# that forces, deletes, tags or stages everything at once. The rest of what
# writes to git is denied for all in settings.json. The hook of this repository,
# which is public and looks for private names before a push, may not be skipped;
# some pushes of others that skip theirs are refused too.
#
# Exit code 2 blocks the command. The hook in settings.json turns any failure of
# this script into one, so a broken guard blocks instead of letting through.
# It keeps an agent from slipping, not one set on getting around it.

verdict=$(jq -r --arg master "$HOME/git/mate" --arg project "${CLAUDE_PROJECT_DIR:-}" \
  --arg dotfiles "$HOME/.dotfiles" '
  "(?:^|[;&|(){}`\n!]|-l?c\\s+[\"\u0027]|\\b(?:then|do|else|command|exec|env|time|sudo|nohup|xargs|eval)\\s)\\s*(?:\\w+=\\S*\\s+)*" as $start
  | "(?:\\S*/)?git(?:\\s+(?:-C|-c|--git-dir|--work-tree|--config-env)\\s+(?:\"[^\"]*\"|\u0027[^\u0027]*\u0027|\\S+)|\\s+-\\S+)*\\s+" as $git
  # ci, po and aa are aliases in .gitconfig
  | "(?<verb>add|stage|commit|push|ci|po|aa)(?<rest>(?=[\\s;&|)`\"\u0027]|$)[^;&|)\n]*)" as $write
  | (.tool_input.command // "" | gsub("\\\\\n"; " ")) as $command
  | [$command | match($start + $git + $write; "g") | .captures | map({(.name): .string}) | add
     | if .verb == "aa" then .rest = " --all" + .rest else . end
     | .verb |= ({ci: "commit", po: "push", aa: "add", stage: "add"}[.] // .)] as $writes
  # Which repository a command is for is not worked out: these may be the dotfiles
  | ((.cwd // "") + "/" | startswith($dotfiles + "/")) as $inside
  | ($inside or ($command | test("\\.dotfiles|--git-dir|--work-tree|GIT_DIR|GIT_WORK_TREE|--global|--system"))) as $dotfiles
  | ($command | test("\\bgit\\s[^;&|\n]*\\bconfig\\s[^;&|\n]*core\\.hookspath[\"\u0027]?\\s+(?!\\d*[<>]|-)[^\\s;&|)]"; "i")) as $sets
  | ($sets or ($command | test("(?:-c|--config-env)[=\\s]*[\"\u0027]?core\\.hookspath=|GIT_CONFIG\\w*="; "i"))) as $unhooks
  | if $dotfiles and ($sets or any($writes[]; .verb == "push" and ($unhooks or (.rest | test("\\s[\"\u0027]?--no-veri")))))
      then "The dotfiles are public: a push may not skip their hook, which looks for private names"
    elif ($writes | length) == 0 then "allow"
    elif $project != $master then "git add, commit and push are for Franco: suggest the commands instead"
    elif any($writes[]; .verb == "push" and (.rest | test("\\s[\"\u0027]?(?:-[a-zA-Z]*[fd]|--(?:force|delete|mirror|prune|tags|follow-tags|all|branches)|\\+|:|tag\\s|\\S*refs/tags|v?\\d+\\.\\d)")))
      then "Mate never forces, deletes or pushes tags"
    elif any($writes[]; .verb == "add" and (.rest | test("\\s[\"\u0027]?(?:-[a-zA-Z]*[Af]|--(?:all|force)|\\.{1,2}/?(?:[\\s\"\u0027]|$)|:|\\*)")))
      then "Mate names each file it stages: untracked files may be private"
    else "allow"
    end') || exit 2

[ "$verdict" = allow ] && exit 0

echo "$verdict" >&2
exit 2
