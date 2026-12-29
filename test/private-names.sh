#!/bin/sh
# Tests for hooks/private-names.sh and hooks/pre-push, with words of this
# repository as if they were private names. And the check itself: no file here,
# nor a commit not pushed yet, may have one of the real ones, where their list
# is (~/git/mate/private-names)

real=$HOME/git/mate/private-names

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

names=$home/names
output=$home/output

# look ARGUMENTS...: the exit code, with what it says in $output
look() { hooks/private-names.sh "$names" "$@" > "$output" 2>&1; echo $?; }
# In parts, as otherwise this very file has it
part=heard
unheard=never-$part-of
head=$(git rev-parse HEAD)
short=$(git rev-parse --short HEAD)

# Looking for them

printf '# ghostty\n\n%s\n' "$unheard" > "$names"
expect_text 0 "$(look)" 'none, with a comment and an empty line'
expect_text '' "$(cat "$output")" 'which says nothing'
expect_text 0 "$(look HEAD)" 'none in a commit'

printf 'some-name\nGHOSTTY\n' > "$names"
expect_text 1 "$(look)" 'one in the files'
expect_text 1 "$(grep -cx README.md "$output")" 'and where'
expect_text 1 "$(look HEAD)" 'one in a commit'
expect_text 1 "$(grep -cx HEAD:README.md "$output")" 'and where'
expect_text 1 "$(echo 'a Ghostty' | look -)" 'one in a text'
echo ghost > "$names"
expect_text 0 "$(echo 'a Ghostty' | look -)" 'only whole words'
echo a-b.c > "$names"
expect_text 0 "$(echo a-bxc | look -)" 'the names are no patterns'

echo flag-nav.sh > "$names"
look > /dev/null
expect_match '*the name of a file (git ls-files), line *' "$(cat "$output")" 'what a file is called'
look HEAD > /dev/null
expect_match "*$short, the name of a file*, line *" "$(cat "$output")" 'also in a commit'
git log -1 --format=%s > "$names"
look HEAD > /dev/null
expect_match "*$short, its authors and message, line 2*" "$(cat "$output")" 'a message'
git log -1 --format=%ae > "$names"
look HEAD > /dev/null
expect_match "*$short, its authors and message, line 1*" "$(cat "$output")" 'an author'

echo a > "$names"; expect_text 2 "$(look no-such-commit)" 'no such commit'
: > "$names"; expect_text 2 "$(look)" 'an empty list'
rm "$names"; expect_text 2 "$(look)" 'no list'

# Before a push, as git calls it: a line for each branch or tag. To a remote
# nobody heard of, so that all is new

list=$home/git/mate/private-names
none=0000000000000000000000000000000000000000
push() { printf '%s\n' "$@" | hooks/pre-push nowhere nowhere 2>&1; echo "exit $?"; }
branch="refs/heads/one $head refs/heads/one $none"

expect_text 'exit 0' "$(push "$branch")" 'without ~/git/mate, nothing to look for'
mkdir -p "$home/git/mate"
expect_match 'Not pushed: there is no list*exit 1' "$(push "$branch")" 'with it, but without the list'
echo "$unheard" > "$list"
expect_text 'exit 0' "$(push "$branch")" 'no names'
echo ghostty > "$list"
expect_match '*README.md*Not pushed: private names*exit 1' "$(push "$branch")" 'a name in the files'
expect_match '*Not pushed*exit 1' "$(push "refs/heads/old $none refs/heads/old $head" "$branch")" 'in the second of two branches'
expect_text 'exit 0' "$(push "(delete) $none refs/heads/old $head")" 'one deleted'
echo acme > "$list"
expect_match '*Not pushed: a private name in what a branch*exit 1' \
  "$(push "refs/heads/acme-fix $head refs/heads/fix $none")" 'a name in the branch'
expect_match '*Not pushed: cannot tell*exit 1' \
  "$(push "refs/heads/one 1111111111111111111111111111111111111111 refs/heads/one $none")" 'a commit that is not there'
: > "$list"
expect_match '*Not pushed*exit 1' "$(push "$branch")" 'an empty list'

# A tag, kept out of the repository
echo acme > "$list"
objects=$(cd "$(git rev-parse --git-path objects)" && pwd)
mkdir "$home/objects"
tag=$(printf 'object %s\ntype commit\ntag one\ntagger A <a@example.com> 1 +0000\n\nFor Acme\n' "$head" |
  GIT_OBJECT_DIRECTORY=$home/objects GIT_ALTERNATE_OBJECT_DIRECTORIES=$objects git hash-object -t tag -w --stdin)
expect_match '*Not pushed: a private name in the tag*exit 1' \
  "$(export GIT_ALTERNATE_OBJECT_DIRECTORIES="$home/objects"; push "refs/tags/one $tag refs/tags/one $none")" 'what a tag says'

# This repository

if [ -r "$real" ]; then
  expect_text '' "$(hooks/private-names.sh "$real" 2>&1)" 'no private name in the files'

  # shellcheck disable=SC2046 # one word each
  set -- $(git rev-list '@{upstream}..HEAD' 2> /dev/null)
  [ "$#" -eq 0 ] || expect_text '' "$(hooks/private-names.sh "$real" "$@" 2>&1)" 'nor in the commits not pushed yet'
else
  echo "no list of names in $real: the repository is not checked"
fi

report
