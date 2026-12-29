#!/bin/sh
# Look for private names in this repository, which is public: those of the
# companies and projects worked on. Tested by test/private-names.sh.
#
#   private-names.sh LIST              in the tracked files, as they are now
#   private-names.sh LIST COMMIT...    in the files, the message and the authors
#                                      of each commit
#   private-names.sh LIST -            in the text on stdin
#
# LIST is a file with a name per line, looked for as whole words in any case;
# empty lines and those that start with # do not count. Exit code 0 when there
# is none, 1 when it told where they are (not which ones), 2 when it could not
# look.

[ -r "${1:-}" ] || { echo "cannot read the list of names: ${1:-none given}" >&2; exit 2; }

names=$(mktemp) && text=$(mktemp) || exit 2
trap 'rm -f "$names" "$text"' EXIT

# An empty line would match everything
sed -e '/^#/d' -e '/^[[:space:]]*$/d' "$1" > "$names"
[ -s "$names" ] || { echo "no names in $1" >&2; exit 2; }
shift

found=0

# told CODE: go on by the exit code of a grep, with where it found names in $text
told() {
  case $1 in
    0) cat "$text"; found=1 ;;
    1) ;;
    *) echo 'the search failed' >&2; exit 2 ;;
  esac
}

# search TEXT_NAME: names in the text on stdin, by line
search() {
  cat > "$text"
  lines=$(grep -n -w -i -F -f "$names" "$text")
  code=$?
  printf '%s\n' "$lines" | sed "s/^\\([0-9]*\\):.*/$1, line \\1/" > "$text"
  told "$code"
}

if [ "${1:-}" = - ]; then
  search 'the text'
  exit "$found"
fi

# Without -n and the line itself, which would have the name
git grep -l -w -i -F -f "$names" "$@" > "$text"
told $?

if [ "$#" -eq 0 ]; then
  files=$(git ls-files) || exit 2
  printf '%s\n' "$files" | search 'the name of a file (git ls-files)'
fi

for commit; do
  short=$(git rev-parse --short "$commit") || exit 2
  files=$(git ls-tree -r --name-only "$commit") || exit 2
  printf '%s\n' "$files" | search "$short, the name of a file (git ls-tree -r --name-only)"
  message=$(git log -1 --format='%an %ae %cn %ce%n%B' "$commit") || exit 2
  printf '%s\n' "$message" | search "$short, its authors and message"
done

exit "$found"
