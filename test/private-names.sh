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

# Commits of one file, in a repository outside this one that has its objects

objects=$(cd "$(git rev-parse --git-path objects)" && pwd)
mkdir "$home/objects"
apart() {
  GIT_OBJECT_DIRECTORY=$home/objects GIT_ALTERNATE_OBJECT_DIRECTORIES=$objects GIT_INDEX_FILE=$home/index "$@"
}

# commit MODE TEXT FILE MESSAGE AUTHOR: its name. Its file is also in the index
commit() {
  blob=$(printf '%s' "$2" | apart git hash-object -w --stdin)
  tree=$(printf '%s blob %s\t%s\0' "$1" "$blob" "$3" | apart git mktree -z)
  apart git read-tree "$tree"
  echo "$4" | GIT_AUTHOR_NAME=$5 GIT_AUTHOR_EMAIL=a GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=a apart git commit-tree "$tree"
}

list=$home/git/mate/private-names
none=0000000000000000000000000000000000000000
mkdir -p "$home/git/mate"
echo acme | tee "$names" > "$list"

# only_in WHAT PLACE COMMIT: that a name only there is found, and not pushed
only_in() {
  expect_text 1 "$(apart look "$3")" "$1"
  expect_match "*$2*" "$(cat "$output")" "$1, and where"
  expect_match '*Not pushed: private names*exit 1' \
    "$(echo "refs/heads/one $3 refs/heads/one $none" | apart hooks/pre-push nowhere nowhere 2>&1; echo "exit $?")" "$1, not pushed"
}

one=$(commit 100644 fine fine fine fine)
expect_text 0 "$(apart look "$one")" 'a commit without'
only_in 'a message' 'its authors and message, line 2' "$(commit 100644 fine fine 'For Acme' fine)"
only_in 'an author' 'its authors and message, line 1' "$(commit 100644 fine fine fine Acme)"
only_in 'a text' ':fine' "$(commit 100644 'For Acme' fine fine fine)"

for file in acme.txt 'é acme' 'a"acme' 'a\acme' "$(printf 'a\nacme')" "$(printf 'a\tacme')"; do
  only_in "the file $file" 'the name of a file' "$(commit 100644 fine "$file" fine fine)"
  expect_text 1 "$(apart look)" "the file $file, not in a commit yet"
done

# Not valid as text, which a disk may refuse but git does not
only_in 'a file with an odd byte' 'the name of a file' "$(commit 100644 fine "$(printf 'a\377 acme')" fine fine)"
expect_text 1 "$(apart look)" 'a file with an odd byte, not in a commit yet'
only_in 'a link to an odd byte' 'where the symbolic link' "$(commit 120000 "$(printf '/a\377/acme')" fine fine fine)"
only_in 'a text with an odd byte' ':fine' "$(commit 100644 "$(printf 'a\377 acme')" fine fine fine)"
only_in 'a message with an odd byte' 'its authors and message' "$(commit 100644 fine fine "$(printf 'a\377 acme')" fine 2> /dev/null)"

only_in 'where a link points to' 'where the symbolic link' "$(commit 120000 /x/acme/y fine fine fine)"
expect_text 1 "$(apart look)" 'where a link points to, not in a commit yet'

for tool in tr cut sed; do
  echo 'exit 1' | stub "$tool"
  expect_text 2 "$(apart look "$one")" "without $tool it could not look"
  rm "$home/stubs/$tool"
done
rm -r "$home/git"

echo a > "$names"; expect_text 2 "$(look no-such-commit)" 'no such commit'
: > "$names"; expect_text 2 "$(look)" 'an empty list'
rm "$names"; expect_text 2 "$(look)" 'no list'

# Before a push, as git calls it: a line for each branch or tag. To a remote
# nobody heard of, so that all is new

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
tag=$(printf 'object %s\ntype commit\ntag one\ntagger A <a@example.com> 1 +0000\n\nFor Acme\n' "$head" |
  apart git hash-object -t tag -w --stdin)
expect_match '*Not pushed: a private name in the tag*exit 1' \
  "$(apart push "refs/tags/one $tag refs/tags/one $none")" 'what a tag says'

# What is in .git/hooks, with a commit checked out from before all this

mkdir -p "$home/old/hooks"
old() { (cd "$home/old" && GIT_DIR=$root/.git GIT_WORK_TREE=$home/old "$root/hooks/installed-pre-push" a b < /dev/null 2>&1; echo "exit $?"); }
expect_match 'Not pushed: there is no */hooks/pre-push *exit 1' "$(old)" 'without the hook'
printf '#!/bin/sh\necho "called $*"\n' > "$home/old/hooks/pre-push"
chmod +x "$home/old/hooks/pre-push"
expect_match 'Not pushed: there is no */hooks/private-names.sh *exit 1' "$(old)" 'without what looks for them'
cp hooks/private-names.sh "$home/old/hooks"
expect_text 'called a b
exit 0' "$(old)" 'with both'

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
