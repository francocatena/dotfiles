#!/bin/sh
# Tests for bin/tab-seen and bin/tab-remote

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

start_tmux

agent() { tmux_ show-options -wqv -t "$1" @agent; }

# tab-seen

for window in 2 3 4; do tmux_ new-window -d -t ":$window" 'sleep 600'; done
tmux_ set-option -w -t :2 @agent 'done'
tmux_ set-option -w -t :3 @agent blocked
expect_text ':2: cleared
:3: not done
:4: not done
:99: not done' "$(in_tmux bin/tab-seen :2 :3 :4 :99 2>&1)" 'tells what it did'
expect_text ' blocked ' "$(agent :2) $(agent :3) $(agent :4)" 'only the one done is cleared'
expect_text yes "$([ "$(tmux_ show-options -wqv -t :2 @agent-since)" -gt 0 ] && echo yes)" 'as of now'
in_tmux bin/tab-seen 2> /dev/null; expect_text 1 $? 'tab-seen needs a tab'

for _ in 2 3 4; do tmux_ kill-window -t :2; done

# tab-remote, on a stand-in for Claude Code: it shows a prompt with what is
# given, and what it gets typed afterwards. "deaf" does not turn it on

cat > "$home/agent" <<'SH'
#!/bin/sh
printf 'hello\n\n❯\302\240%b\n\n  status' "$1"
read -r line
[ "$2" = deaf ] || printf '\n%s is active\n' "$line"
exec sleep 600
SH
chmod +x "$home/agent"

mkdir "$home/fast"
printf '#!/bin/sh\nexec /bin/sleep 0.5\n' > "$home/fast/sleep"
chmod +x "$home/fast/sleep"
remote() { PATH="$home/fast:$PATH" in_tmux bin/tab-remote "$@"; }

# session NAME TEXT [deaf]: a tab that shows TEXT after the prompt
session() {
  tmux_ kill-window -t :2 2> /dev/null
  tmux_ new-window -d -t :2 -n "$1" "'$home/agent' '$2' ${3:-}"
  expect_soon 1 "$1 starts" eval 'tmux_ capture-pane -p -t :2 | grep -c status'
}

session empty ''
expect_text 'empty: on' "$(remote :2)" 'an empty prompt'
expect_text 'empty: already on' "$(remote :2)" 'only once'
session hint '\033[2mTry "fix the tests"\033[0m'
expect_text 'hint: on' "$(remote :2)" 'a suggestion is not typed'
session draft 'half a thought'
expect_text 'draft: something typed, left alone' "$(remote :2)" 'something typed'
session coloured '\033[38;5;2mgreen\033[0m'
expect_text 'coloured: something typed, left alone' "$(remote :2)" 'in a colour that is not dim'
expect_text 0 "$(tmux_ capture-pane -p -t :2 | grep -c remote)" 'nothing is sent there'

for state in working blocked; do
  session busy ''
  tmux_ set-option -w -t :2 @agent "$state"
  expect_text "busy: $state, left alone" "$(remote :2)" "one $state"
done
session finished ''
tmux_ set-option -w -t :2 @agent 'done'
expect_text 'finished: on' "$(remote :2)" 'one that is done'

session deaf '' deaf
expect_match 'deaf: check it*❯*' "$(remote :2)" 'it did not turn on'
tmux_ kill-window -t :2
tmux_ new-window -d -t :2 -n shell 'sleep 600'
expect_text 'shell: no prompt, left alone
:99: no such tab' "$(remote :2 :99)" 'no session, no tab'
remote 2> /dev/null; expect_text 1 $? 'tab-remote needs a tab'

report
