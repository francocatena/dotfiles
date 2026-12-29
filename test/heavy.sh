#!/bin/sh
# Tests for bin/heavy, with slots of its own

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

export HEAVY_DIR="$home/slots"
unset HEAVY_SLOTS

# It looks again every five seconds: here, sooner
mkdir "$home/fast"
printf '#!/bin/sh\nexec /bin/sleep 0.1\n' > "$home/fast/sleep"
chmod +x "$home/fast/sleep"

heavy() { PATH="$home/fast:$PATH" "$root/bin/heavy" "$@"; }

# start NAME [COMMAND...]: in the background, until released. What it says goes
# to NAME.said
start() {
  name=$1
  heavy "$name" sh -c "touch '$home/$name.runs'; until [ -e '$home/$name.release' ]; do /bin/sleep 0.05; done" \
    2> "$home/$name.said" &
}
release() { touch "$home/$1.release"; }
runs() { [ -e "$home/$1.runs" ] && echo yes; }
said() { sed 's/[0-9][0-9]:[0-9][0-9]/TIME/g' "$home/$1.said"; }

# The command as it is

expect_text 'a b|c' "$(heavy one printf '%s|%s' 'a b' c 2> /dev/null)" 'the arguments, whole'
expect_text in "$(echo in | heavy one cat 2> /dev/null)" 'its input'
usual=$(($(ps -o ni= -p $$)))
# shellcheck disable=SC2016 # the inner shell's own
expect_text $((usual + 15 > 20 ? 20 : usual + 15)) "$(($(heavy one sh -c 'ps -o ni= -p $$' 2> /dev/null)))" 'gives way to the rest'
heavy one sh -c 'exit 7' 2> /dev/null
expect_text 7 $? 'its exit code'
expect_text 'heavy: one runs in slot 1 at' "$(heavy one true 2>&1 | sed 's/ [0-9:]*$//')" 'says where it runs'
expect_text '' "$(find "$HEAVY_DIR" -name '*.who')" 'and leaves no name behind'

heavy one 2> /dev/null; expect_text 64 $? 'no command'
for slots in 0 -1 two 1.5; do
  HEAVY_SLOTS=$slots "$root/bin/heavy" one true 2> /dev/null
  expect_text 64 $? "HEAVY_SLOTS=$slots"
done

# Two at once, the third waits

start a; expect_soon yes 'the first runs' runs a
start b; expect_soon yes 'the second runs' runs b
start c; expect_soon 'heavy: c waits; running: a since TIME,b since TIME' 'the third waits, and says for whom' said c
sleep 0.5; expect_text '' "$(runs c)" 'it still does'
release b; expect_soon yes 'until one ends' runs c
expect_soon 'heavy: c runs in slot 2 at TIME' 'in its slot' eval 'said c | tail -n 1'
start d; expect_soon 1 'and a fourth waits' grep -c waits "$home/d.said"
release c; expect_soon yes 'for its turn' runs d
release a; release d; wait

export HEAVY_SLOTS=1
rm -f "$home"/*.runs "$home"/*.release
start a; expect_soon yes 'a single slot' runs a
start b; expect_soon 1 'taken' grep -c waits "$home/b.said"
release a; release b; wait
expect_text yes "$(runs b)" 'and then free'

# A holder that is killed, and what a command leaves running, keep no slot

rm -f "$home"/*.runs "$home"/*.release
start a; holder=$!; expect_soon yes 'one runs' runs a
# The background job is a shell, or the script itself where the shell saves one
pkill -9 -P "$holder" -f bin/heavy || kill -9 "$holder"
wait "$holder" 2> /dev/null
start b; expect_soon yes 'its slot is free once killed' runs b
release a; release b; wait
heavy c sh -c '/bin/sleep 3 > /dev/null 2>&1 &' 2> /dev/null
started=$(date +%s)
heavy d true 2> /dev/null
expect_text yes "$([ $(($(date +%s) - started)) -lt 2 ] && echo yes)" 'nor does what it left running'

# Reached through a link, it uses the same slots
unset HEAVY_DIR
mkdir "$home/linked"
ln -s "$root/bin/heavy" "$home/linked/heavy"
"$home/linked/heavy" one true 2> /dev/null
expect_text 1 "$(ls "$home/git/mate/heavy/slots")" 'the usual slots, through a link'

report
