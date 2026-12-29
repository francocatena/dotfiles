#!/bin/sh
# This repository is public: no file in it, nor a commit about to be pushed, may
# have the names of the companies and projects worked on. They are outside, in
# ~/git/mate/private-names (or PRIVATE_NAMES), one per line; empty lines and
# those that start with # do not count. Without that file, as anywhere but at
# home, only the check itself is tested.
#
# It tells where a name is, not which one

names=${PRIVATE_NAMES:-$HOME/git/mate/private-names}

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

# list FILE: its names, for grep. An empty line would match everything
list() { sed -e '/^#/d' -e '/^[[:space:]]*$/d' "$1" > "$home/list"; }
places() { git grep -n -w -i -F -f "$home/list" "$@" | sed 's/^\([^:]*:\([^:]*:\)\{0,1\}[0-9]*\):.*/\1/'; }

# The check

mkdir "$home/invented"
printf 'fine\n~/git/Acme/site\n' > "$home/invented/one"
printf 'acmes\nplacme\n' > "$home/invented/two"
printf '# Companies\n\nacme\nsome-one\n' > "$home/invented-names"
list "$home/invented-names"
expect_text one:2 "$(cd "$home/invented" && places --no-index)" 'finds a name, as a whole word'

# The repository

if [ -r "$names" ]; then
  list "$names"
  expect_text yes "$([ -s "$home/list" ] && echo yes)" 'there are names to look for'
  expect_text '' "$(places)" 'no private name in the files'
  expect_text '' "$(git ls-files | grep -n -w -i -F -f "$home/list" | cut -d : -f 1)" 'nor in what they are called'

  for commit in $(git rev-list '@{upstream}..HEAD' 2> /dev/null); do
    short=$(git rev-parse --short "$commit")
    expect_text '' "$(places "$commit")" "nor in the files of $short, not pushed yet"
    expect_text '' "$(git log -1 --format=%B "$commit" | grep -n -w -i -F -f "$home/list" | cut -d : -f 1)" "nor in its message"
  done
else
  echo "no list of names in $names: the repository is not checked"
fi

report
