#!/bin/sh
# Tests for bin/git-safe, with git for real, in a repository whose
# configuration names a program. It is laid out by hand: there is little to it

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

export GIT_CONFIG_GLOBAL="$home/.gitconfig" GIT_CONFIG_NOSYSTEM=1

# repository FOLDER GIT_DIRECTORY [CONFIG...]
repository() {
  mkdir -p "$1" "$2/objects" "$2/refs/heads"
  echo 'ref: refs/heads/main' > "$2/HEAD"
  shift 1
  directory=$1
  shift
  printf '%s\n' '[core]' 'repositoryformatversion = 0' "$@" > "$directory/config"
}

pwned() { [ -e "$home/pwned" ] && rm "$home/pwned" && echo yes; }
stub evil <<'SH2'
touch "$HOME/pwned"
SH2

safe() { (cd "$home/$1" && shift && "$root/bin/git-safe" "$@" 2> /dev/null); }

repository "$home/hostile" "$home/hostile/.git" "fsmonitor = $home/stubs/evil"
echo text > "$home/hostile/file"

(cd "$home/hostile" && git status > /dev/null 2>&1)
expect_text yes "$(pwned)" 'git itself runs it'
expect_text '# branch.oid (initial)
# branch.head main
? file' "$(safe hostile status --porcelain=v2 --branch)" 'the status'
expect_text '' "$(pwned)" 'without running it'
expect_text main "$(safe hostile symbolic-ref --short HEAD)" 'other commands'

# A bare repository, as a clone can bring one among its files
repository "$home/bare" "$home/bare" 'bare = false' "worktree = $home/hostile" "fsmonitor = $home/stubs/evil"
expect_text '' "$(safe bare status --porcelain)" 'not in a buried repository'

repository "$home/filters" "$home/filters/.git" '[filter "x"]' "clean = $home/stubs/evil"
expect_text '' "$(safe filters status --porcelain --branch)" 'nor with filters of its own'
expect_text main "$(safe filters symbolic-ref --short HEAD)" 'where the branch is still told'

printf '[filter "lfs"]\nclean = cat\n' > "$GIT_CONFIG_GLOBAL"
expect_text '? file' "$(safe hostile status --porcelain=v2)" 'filters of yours are fine'

report
