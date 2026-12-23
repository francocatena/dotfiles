#!/bin/sh
# What the tests share, sourced by each of them: a home directory of its own,
# stand-ins for programs, a tmux server and the checks. Nothing here, nor in
# the tests, touches your home, your tmux or the network.

cd "$(dirname "$0")/.." || exit 1

root=$PWD
home=$(mktemp -d)
socket=$home/tmux
passed=0
failed=0

export HOME="$home"
export PATH="$home/stubs:$PATH"
unset TMUX TMUX_PANE ZAI_API_KEY ANTHROPIC_BASE_URL XDG_CACHE_HOME
mkdir "$home/stubs"

tmux_() { tmux -S "$socket" "$@"; }

cleanup() {
  exec 3>&-
  tmux_ kill-server 2> /dev/null
  rm -rf "$home"
}
trap cleanup EXIT

# stub NAME: a program that stands in for NAME, its script on stdin
stub() {
  { echo '#!/bin/sh'; cat; } > "$home/stubs/$1"
  chmod +x "$home/stubs/$1"
}

# A server with this repository's configuration and a client, so that windows
# can be looked at. Window 1 is where you are
start_tmux() {
  ln -s "$root/.tmux" "$home/.tmux"
  tmux_ -f /dev/null new-session -d -s test -x "${1:-120}" -y 30 'sleep 600'
  tmux_ source-file "$root/.tmux.conf"
  tmux_ move-window -r

  mkfifo "$home/client"
  tmux_ -C attach < "$home/client" > /dev/null 2>&1 &
  exec 3> "$home/client"
  expect_soon 1 'a client attaches' tmux_ display-message -p '#{session_attached}'
}

# in_tmux COMMAND...: run it as if from the server, outside of any pane
in_tmux() { TMUX=$socket,1,0 "$@"; }

# expect_text EXPECTED GOT DESCRIPTION
expect_text() {
  if [ "$1" = "$2" ]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "FAIL $3: expected '$1', got '$2'"
  fi
}

# expect_match PATTERN GOT DESCRIPTION, for a shell pattern
expect_match() {
  # shellcheck disable=SC2254
  case $2 in
    $1) passed=$((passed + 1)) ;;
    *)
      failed=$((failed + 1))
      echo "FAIL $3: expected something like '$1', got '$2'"
      ;;
  esac
}

# expect_soon EXPECTED DESCRIPTION COMMAND...: give the output of COMMAND up to
# five seconds to be the one expected
expect_soon() {
  expected=$1
  description=$2
  shift 2
  tries=0

  while got=$("$@" 2> /dev/null); [ "$got" != "$expected" ] && [ "$tries" -lt 50 ]; do
    tries=$((tries + 1))
    sleep 0.1
  done

  expect_text "$expected" "$got" "$description"
}

# The last line of every test
report() {
  echo "$passed passed, $failed failed"
  [ "$failed" -eq 0 ]
}
