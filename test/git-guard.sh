#!/bin/sh
# Tests for claude/git-guard.sh: who may add, commit and push, and how
#
#   test/git-guard.sh

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

# guard PROJECT COMMAND [FOLDER]: the exit code Claude Code would see, in a folder
guard() {
  jq -n --arg command "$2" --arg cwd "${3:-/x}" '{tool_name: "Bash", tool_input: {command: $command}, cwd: $cwd}' |
    CLAUDE_PROJECT_DIR=$1 "$root/claude/git-guard.sh" 2> /dev/null
  echo $?
}

master=$home/git/mate
other=$home/git/other
newline='
'

# shellcheck disable=SC2016 # the guard gets the command as written
for command in 'git add a' 'git commit -am"Fix it"' 'git push' 'git stage a' 'git -C /x push' \
  'git -C "/x y" commit -m a' 'git -c a.b=c commit' 'git --no-pager push' '/usr/bin/git push' \
  'cd /x && git push' 'cd /x;git push' '(git push)' 'echo $(git push)' "sh -c 'git push'" \
  'GIT_DIR=/x git push' 'command git push' 'if true; then git push; fi' \
  "ls${newline}git push" "git \\${newline}push"; do
  expect_text 2 "$(guard "$other" "$command")" "others may not: $command"
done

for command in 'git status' 'git log --grep push' 'git diff' 'git stash list' 'ls add' \
  'grep "git push" README.md' 'git log -- commit' 'digit push' 'git config push.default'; do
  expect_text 0 "$(guard "$other" "$command")" "others may: $command"
done

for command in 'git add lib/a.ex' 'git add .github/a.yml' 'git add ../a' 'git add -u' 'git commit -am"Fix it"' \
  'git commit -m "Move to 1.2.3 -f :x"' 'git push' 'git push origin master' 'cd /x && git add a && git push'; do
  expect_text 0 "$(guard "$master" "$command")" "Mate may: $command"
done

for command in 'git push --force' 'git push -f' 'git push -uf origin a' 'git push --force-with-lease' \
  'git push origin +master' 'git push origin :master' 'git push --delete origin a' 'git push -d origin a' \
  'git push --tags' 'git push --follow-tags' 'git push origin v1.2.3' 'git push origin refs/tags/a' \
  'git push --mirror' 'git add -A' 'git add --all' 'git add .' 'git add ./' 'git add -f .env' \
  "git add '*'" 'git add :/' 'git -C /x add .' 'git add a && git push -f'; do
  expect_text 2 "$(guard "$master" "$command")" "Mate may not: $command"
done

# The aliases in .gitconfig, all of those that write

expect_text 'aa ci po' "$(git config --file .gitconfig --get-regexp '^alias\.' '^(add|stage|commit|push)' |
  sed 's/^alias\.\([^ ]*\) .*/\1/' | sort | paste -s -d ' ' -)" 'the aliases it knows'

for command in 'git ci -m a' 'git po' 'git po master' 'git aa' 'git -C /x po'; do
  expect_text 2 "$(guard "$other" "$command")" "others may not: $command"
done
for command in 'git ci -m "Fix it"' 'git po master'; do
  expect_text 0 "$(guard "$master" "$command")" "Mate may: $command"
done
for command in 'git aa' 'git po -f master' 'git po +master' 'git po :master' 'git po --tags' 'git po v1.2.3'; do
  expect_text 2 "$(guard "$master" "$command")" "Mate may not: $command"
done
expect_text 0 "$(guard "$other" 'git log --grep po ci')" 'others may: words like them'

# The hook of this repository may not be skipped. Those of others may

dotfiles=$home/.dotfiles

for command in 'git push --no-verify' 'git push origin master --no-verify' 'git push --no-verif' 'git po master --no-verify' \
  'git -c core.hooksPath=/dev/null push' 'git -c Core.HooksPath= push' 'git --config-env=core.hooksPath=EMPTY push' \
  'git --config-env core.hooksPath=EMPTY push' "git -c 'core.hooksPath=/x y' push" \
  'GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0= git push' \
  'export GIT_CONFIG_COUNT=1; git push' 'GIT_CONFIG_GLOBAL=/x git push' \
  'git add a && git push --no-verify' 'cd bin && git push --no-verify' 'git config core.hooksPath /x && git push'; do
  expect_text 2 "$(guard "$master" "$command" "$dotfiles")" "Mate may not, in the dotfiles: $command"
  expect_text 2 "$(guard "$master" "$command" "$dotfiles/bin")" "nor below: $command"
  expect_text 0 "$(guard "$master" "$command" "$home/git/other")" "Mate may, elsewhere: $command"
  expect_text 0 "$(guard "$master" "$command" "$dotfiles-two")" "nor is a folder alike the dotfiles: $command"
done

# shellcheck disable=SC2016 # the guard gets the command as written
for command in 'cd ~/.dotfiles && git push --no-verify' 'git -C ~/.dotfiles push --no-verify' \
  'cd "$HOME/.dotfiles"; git push --no-verify' "(cd '$dotfiles' && git push --no-verify)" \
  "sh -c 'cd ~/.dotfiles && git push --no-verify'" 'pushd ~/.dotfiles && git push --no-verify' \
  'cd -P ~/.dotfiles && git push --no-verify' 'git --git-dir ~/.dotfiles/.git push --no-verify' \
  'git --git-dir=/x push --no-verify' 'git --work-tree /x push --no-verify' 'GIT_DIR=/x git push --no-verify' \
  'export GIT_WORK_TREE=/x; git push --no-verify'; do
  expect_text 2 "$(guard "$master" "$command" "$master")" "Mate may not, from its folder: $command"
done

for command in 'git config core.hooksPath /x' "git config core.hooksPath ''" 'git config set core.hookspath /x' \
  'git config --local core.hooksPath /x'; do
  expect_text 2 "$(guard "$other" "$command" "$dotfiles")" "nobody may, in the dotfiles: $command"
  expect_text 0 "$(guard "$other" "$command" "$other")" "others may, elsewhere: $command"
done
for command in 'git -C ~/.dotfiles config core.hooksPath /x' 'git config --global core.hooksPath /x' \
  'git config --file ~/.dotfiles/.git/config core.hooksPath /x'; do
  expect_text 2 "$(guard "$other" "$command" "$other")" "nobody may, from elsewhere: $command"
done

for command in 'git push' 'git push -n' 'git push --dry-run --verify' 'git -c a.b=c push' \
  'git commit -m "Refuse core.hooksPath and --no-verify" && git push' 'git config core.hooksPath' \
  'git config --get core.hooksPath 2> /dev/null' 'git config --unset core.hooksPath' 'grep -c core.hooksPath README.md'; do
  expect_text 0 "$(guard "$master" "$command" "$dotfiles")" "Mate may, in the dotfiles: $command"
done

expect_text 2 "$(guard '' 'git push')" 'no project counts as another'
expect_text 2 "$(echo 'not json' | "$root/claude/git-guard.sh" 2> /dev/null; echo $?)" 'what it cannot read is blocked'

report
