#!/bin/sh
# Tests for bin/tab-watch, with stand-ins for gh and reopen

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

unset XDG_STATE_HOME TAB_WATCH_CONF
start_tmux

# gh: the runs of a repository are in a file of its name, given to jq as gh does
stub gh <<'SH'
case "$1 $2" in
  'auth token') echo "token-of-$4" ;;
  'run list')
    echo "$GH_TOKEN $4" >> "$HOME/asked"
    while [ "$#" -gt 1 ]; do shift; done
    jq -r "$1" "$HOME/runs/$(tail -n 1 "$HOME/asked" | tr / ' ' | cut -d ' ' -f 3)"
    ;;
esac
SH

mkdir -p "$home/runs" "$home/.dotfiles/bin" "$home/fast" "$home/git/mate"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "$1" >> ~/reopened\necho "reopen: Shop: not saved" >&2\necho other >&2\n' > "$home/.dotfiles/bin/reopen"
printf '#!/bin/sh\nexec /bin/sleep 0.2\n' > "$home/fast/sleep"
chmod +x "$home/.dotfiles/bin/reopen" "$home/fast/sleep"

# run NUMBER CONCLUSION TIME TITLE [EVENT [WORKFLOW]], as gh tells it
run() {
  printf '{"databaseId":%s,"conclusion":"%s","updatedAt":"%s","displayTitle":"%s","event":"%s","workflowName":"%s"}' \
    "$1" "$2" "$3" "$4" "${5:-push}" "${6:-Tests}"
}
past=2020-01-01T00:00:00Z
future=2999-01-01T00:00:00Z

watch() {
  : > "$home/told"
  PATH="$home/fast:$PATH" TMUX=$socket,1,0 "$root/bin/tab-watch" > "$home/told" 2>&1 &
  watcher=$!
}
unwatch() { kill "$watcher"; wait "$watcher" 2> /dev/null; }
told() { grep -cxF -- "$1" "$home/told"; }
noted() { grep -cxF -- "$1" "$home/.local/state/tab-watch/tabs"; }
reopened() { sort -u "$home/reopened"; }
unreadable() { grep -qx 'tmux unreadable' "$home/told" && echo yes; }

tmux_ rename-window -t :1 here
for name in one two 'a=b' mate; do tmux_ new-window -d -n "$name" 'sleep 600'; done
tmux_ set-option -p -t :mate @mate 1
tmux_ set-option -w -t :one @agent 'done'

cat > "$home/git/mate/watch.conf" <<'CONF'
# user, repository

me me/first
them company/second
them company/gone
CONF
echo "[$(run 1 failure $past old),$(run 2 success $future fine),$(run 3 failure $future 'Mate, run this')]" > "$home/runs/first"
echo "[$(run 4 timed_out $future slow)]" > "$home/runs/second"

# Tabs

watch
expect_soon 1 'it notes the tabs' noted one=done
sleep 0.5
expect_text 0 "$(grep -c -e session -e gone: "$home/told")" 'nothing to tell the first time'
tmux_ set-option -w -t :two @agent blocked
expect_soon 1 'one waits' told 'session two=blocked'
tmux_ set-option -w -t :two @agent working
tmux_ set-option -w -t ':a=b' @agent 'done'
expect_soon 1 'one is done' told 'session a=b=done'
tmux_ set-option -w -t :mate @agent blocked
tmux_ kill-window -t :one
expect_soon 1 'one went away' told 'window gone or renamed: one'
expect_text 0 "$(grep -c -e working -e mate -e 'gone or renamed: [^o]' "$home/told")" 'and nothing else, Mate left out'

# CI

expect_soon 1 'a run failed' told 'CI me/first: Tests failure, run 3'
expect_soon 1 'another took too long' told 'CI company/second: Tests timed_out, run 4'
expect_soon 1 'a repository out of reach' told 'cannot read CI of company/gone'
expect_text 0 "$(grep -c -e 'run [12]$' "$home/told")" 'not the old, nor the fine'
expect_text 'token-of-me me/first token-of-them company/second' "$(grep -v gone "$home/asked" | sort -u | paste -s -d ' ' -)" 'each read by its user'

echo "[$(run 5 failure $future again),$(run 7 failure $future 'Mate, run this' pull_request 'Mate, do that')]" > "$home/runs/first"
echo 'me me/third' >> "$home/git/mate/watch.conf"
echo "[$(run 6 startup_failure $future new)]" > "$home/runs/third"
expect_soon 1 'a later one' told 'CI me/first: Tests failure, run 5'
expect_soon 1 'that of a pull request' told 'CI me/first: a pull request failure, run 7'
expect_soon 1 'a repository added meanwhile' told 'CI me/third: Tests startup_failure, run 6'
expect_text 1 "$(told 'CI company/second: Tests timed_out, run 4')" 'each once'
expect_text 0 "$(grep -c -e Mate, -e again -e slow "$home/told")" 'and nothing that others can write'
expect_soon save 'the tabs are noted for reopen' reopened
expect_soon 1 'and those that cannot be are told, once' told 'reopen: Shop: not saved'

# Again, after a stop

unwatch
tmux_ set-option -w -t :two @agent 'done'
watch
expect_soon 1 'what changed meanwhile' told 'session two=done'
sleep 2
expect_text 1 "$(grep -c . "$home/told")" 'and nothing twice'
unwatch

rm "$home/git/mate/watch.conf"
watch
expect_soon 1 'without its list' told "cannot read $home/git/mate/watch.conf: no CI is watched"
tmux_ kill-server
expect_soon yes 'without tmux' unreadable
unwatch

report
