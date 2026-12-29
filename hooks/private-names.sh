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

names=$(mktemp) && text=$(mktemp) && places=$(mktemp) && files=$(mktemp) || exit 2
trap 'rm -f "$names" "$text" "$places" "$files"' EXIT

# An empty line would match everything
sed -e '/^#/d' -e '/^[[:space:]]*$/d' "$1" > "$names"
[ -s "$names" ] || { echo "no names in $1" >&2; exit 2; }
shift

found=0

# told CODE: go on by the exit code of a grep, with where it found names in $places
told() {
  case $1 in
    0) cat "$places"; found=1 ;;
    1) ;;
    *) echo 'the search failed' >&2; exit 2 ;;
  esac
}

# search WHAT: names in $text, by line. Never at the end of a pipe: what it
# found would be lost there
search() {
  # Where a byte is not valid as text grep may miss names, so then it goes by bytes
  if iconv -f UTF-8 -t UTF-8 "$text" > /dev/null 2>&1; then
    grep -a -n -w -i -F -f "$names" "$text" > "$places"
  else
    LC_ALL=C grep -a -n -w -i -F -f "$names" "$text" > "$places"
  fi
  code=$?

  # Not the line itself, which has the name
  lines=$(LC_ALL=C sed "s/^\\([0-9]*\\):.*/$1, line \\1/" "$places") || exit 2
  printf '%s\n' "$lines" > "$places"
  told "$code"
}

# search_files WHAT COMMAND...: names in what files are called and in where
# symbolic links point to, which git grep leaves out. The command lists them
# with their mode and object, with -z as otherwise git escapes some. By bytes,
# as tr stops at one that is not valid as text
search_files() {
  what=$1; shift
  "$@" > "$places" || exit 2
  LC_ALL=C tr '\n\0' ' \n' < "$places" > "$files" || exit 2
  links=$(LC_ALL=C sed -n 's/^120000 \(blob \)\{0,1\}\([0-9a-f]*\).*/\2/p' "$files") || exit 2

  LC_ALL=C cut -f 2- "$files" > "$text" || exit 2
  search "$what, the name of a file"

  for link in $links; do
    git cat-file blob "$link" > "$text" || exit 2
    search "$what, where the symbolic link $link points to"
  done
}

if [ "${1:-}" = - ]; then
  cat > "$text"
  search 'the text'
  exit "$found"
fi

git grep -l -w -i -F -f "$names" "$@" > "$places"
told $?

[ "$#" -gt 0 ] || search_files 'git ls-files' git ls-files -s -z

for commit; do
  short=$(git rev-parse --short "$commit") || exit 2
  search_files "$short" git ls-tree -r -z "$commit"
  git log -1 --format='%an %ae %cn %ce%n%B' "$commit" > "$text" || exit 2
  search "$short, its authors and message"
done

exit "$found"
