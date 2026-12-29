#!/bin/sh
# Tests for claude/statusline-command.sh, with /bin/bash as Claude Code runs it
# (3.2 on macOS). What it does for tmux is in agent-attention.sh and
# agent-title.sh

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

escape=$(printf '\033')
red='220;50;47' orange='203;75;22' yellow='181;137;0' green='133;153;0'

ln -s "$root" "$home/.dotfiles"
mkdir -p "$home/code/shop/app/models" "$home/code/other" "$home/code/my shop"

# Git tells what $home/git holds, nothing when it is not there
stub git <<'SH'
cat "$HOME/git" 2> /dev/null || exit 128
SH

git_status() { printf '%s\n' "$@" > "$home/git"; }

# raw FIELDS: the line for a session with these JSON fields
raw() {
  printf '{"workspace":{"current_dir":"%s","project_dir":"%s/code/shop"},"model":{"display_name":"Opus"}%s}' \
    "$home${dir:-/code/shop}" "$home" "${1:+,$1}" |
    COLUMNS=${columns:-80} /bin/bash claude/statusline-command.sh 2>&1
}

plain() { sed "s/$escape\[[0-9;]*m//g"; }
line() { raw "$@" | plain; }

# The line with its padding squeezed
short() { line "$@" | sed 's/   */  /g'; }

# Left: folder and git

expect_text 'shop  Opus' "$(short)" 'the project'
expect_text 'shop › app/models  Opus' "$(dir=/code/shop/app/models short)" 'a folder inside it'
expect_text 'other  Opus' "$(dir=/code/other short)" 'a folder outside it'
expect_text 'my shop  Opus' "$(dir='/code/my shop' short)" 'a folder with spaces'

git_status '# branch.oid 1234567890' '# branch.head master' '# branch.ab +0 -0'
expect_text 'shop  ⎇ master ✓  Opus' "$(short)" 'a clean branch'

git_status '# branch.oid 1234567890' '# branch.head (detached)'
expect_text 'shop  ⎇ 1234567 ✓  Opus' "$(short)" 'a detached commit'

git_status '# branch.oid 1234567890' '# branch.head master' '# branch.ab +2 -3' \
  '1 M. N... 1 1 1 a a staged' '1 .M N... 1 1 1 a a modified' '1 MM N... 1 1 1 a a both' \
  '2 R. N... 1 1 1 a a R100 renamed' 'u UU N... 1 1 1 1 a a a conflict' '? new' '? newer'
expect_text 'shop  ⎇ master !1 +3 ~2 ?2 ↑2 ↓3  Opus' "$(short)" 'everything at once'
rm "$home/git"

# Right: model, style, usage, modes

expect_text 'shop  Opus' "$(short '"output_style":{"name":"default"}')" 'the default style'
expect_text 'shop  Opus · Concise' "$(short '"output_style":{"name":"Concise"}')" 'another style'
expect_text 'shop  Opus  7d 9%' "$(short '"rate_limits":{"seven_day":{"used_percentage":9.7}}')" 'the weekly limit'

week() { short "\"rate_limits\":{\"seven_day\":{\"used_percentage\":9,\"resets_at\":$1}}"; }
in_minutes() { echo $(($(date +%s) + $1 * 60)); }
for case in 3185:2d5h 2890:2d 1440:1d 1439:23h59m 240:4h 35:35m; do
  expect_match "shop  Opus  7d 9% -*% (${case#*:})" "$(week "$(in_minutes "${case%:*}")")" "${case#*:} until the week ends"
done

# How far from an even use, which is 50% with 302400 seconds left, and its
# colour, also of the time left. Some seconds to spare, as they go by meanwhile
with_left() {
  resets=$(($(date +%s) + $2))
  raw "\"rate_limits\":{\"seven_day\":{\"used_percentage\":$1,\"resets_at\":$resets}}"
}
for case in "50:302400:$green:0%" "43:235870:$green:-18%" "50:305400:$green:0%" "50:305450:$yellow:+1%" \
  "50:390090:$yellow:+14%" "50:390130:$red:+15%" "100:60:$green:0%" "0:604800:$green:0%" "100:604800:$red:+100%" \
  "0:60:$green:-100%"; do
  IFS=: read -r used left colour off <<CASE
$case
CASE
  shown=$(with_left "$used" "$left")
  expect_match "*$escape\[38;2;${colour}m$off$escape\[0m $escape\[38;2;${colour}m(*)*" "$shown" "$used% with $left seconds left is $off"
done
expect_match "*$escape\[38;2;${red}m90%*$escape\[38;2;${green}m-10%*" "$(with_left 90 60)" 'the percentage keeps its own colour'

for resets in "$(in_minutes -1)" 0 null '"soon"'; do
  expect_text 'shop  Opus  7d 9%' "$(week "$resets")" "no time left for $resets"
done

expect_text 'shop  Opus  INSERT' "$(short '"vim":{"mode":"INSERT"}')" 'insert mode'
expect_text 'shop  Opus  NORMAL' "$(short '"vim":{"mode":"NORMAL"}')" 'normal mode'
expect_text 'shop  Opus  @reviewer' "$(short '"agent":{"name":"reviewer"}')" 'an agent'

context() { raw "\"context_window\":{\"used_percentage\":$1}"; }

expect_text 'shop  Opus  ━━━━━━━━━━ 0%' "$(context 0 | plain | sed 's/   */  /g')" 'an empty context'

# The used part of the bar and its colour, for each level
for case in "4:0:$green" "39:4:$green" "40:4:$yellow" "60:6:$orange" "80:8:$red" "100:10:$red"; do
  used=${case%%:*}
  rest=${case#*:}
  steps=$(printf '%*s' "${rest%%:*}" '' | sed 's/ /━/g')
  expect_match "*$escape\[38;2;${rest#*:}m$steps$escape*" "$(context "$used")" "a context at $used%"
done

# Names and numbers that try to run something

# shellcheck disable=SC2016
evil='a[$(touch $HOME/pwned)]'
expect_text 'shop  Opus' "$(short "\"context_window\":{\"used_percentage\":\"$evil\"}")" 'a percentage that is no number'
(dir="/code/shop\\u001fp\\u001fs\\u001f$evil"; short) > /dev/null
expect_text no "$([ -e "$home/pwned" ] || echo no)" 'a folder with separators in its name'
expect_text 'shop  Opus' "$(dir='/code/other\\u001b[31m/../shop' short)" 'or with colours'

# As wide as the terminal, two columns less on each side
width() { awk '{ print length }' | LC_ALL=C tr -d ' '; }
full='"output_style":{"name":"Concise"},"context_window":{"used_percentage":15}'
wide=$(columns=100 line "$full" | sed 's/[━·]/-/g')
expect_text 96 "${#wide}" 'the width'
expect_text 'shop  Opus' "$(columns=5 line)" 'a narrow terminal'

# Z.ai, its usage from a background fetch and a cache

cache=$home/.cache/claude/zai-quota
now=$(date +%s)
mkdir -p "$home/.cache/claude"

stub curl <<'SH'
echo "$@" >> "$HOME/curl"
cat > "$HOME/curl-input"
cat <<'JSON'
{"success":true,"data":{"limits":[
  {"type":"CREDIT_LIMIT","usage":900,"currentValue":270,"remaining":630,"percentage":30.5,"nextResetTime":4102444800000},
  {"type":"CREDIT_LIMIT","usage":100,"currentValue":12,"remaining":88,"percentage":12.9,"nextResetTime":4102444800000},
  {"type":"OTHER","usage":1,"currentValue":1,"remaining":0,"percentage":99}]}}
JSON
SH

zai() {
  ANTHROPIC_BASE_URL=${url:-https://api.z.ai/api/anthropic} ZAI_API_KEY=test-key short
}

fetches() { grep -c . "$home/curl" 2> /dev/null || true; }

expect_text 'shop  Opus' "$(url=https://example.com zai)" 'another provider'
expect_text '' "$(fetches)" 'which asks nothing'

expect_text 'shop  Opus' "$(zai)" 'Z.ai, its usage not known yet'
expect_soon '12 30 4102444800 4102444800' 'which it fetches, the shorter window first' cut -d ' ' -f 3- "$cache"
expect_match 'shop  Opus  Z.ai 5h 12% (*h*)  7d 30% +30% (*d*)' "$(zai)" 'Z.ai'
expect_text 1 "$(fetches)" 'one fetch a minute'
expect_text 'Authorization: test-key' "$(cat "$home/curl-input")" 'the key is sent'
expect_text 0 "$(grep -c test-key "$home/curl")" 'but not as an argument, which anyone can see'

echo "$now $((now - 60)) 12 30 $((now + 35 * 60 - 5))" > "$cache"
expect_text 'shop  Opus  Z.ai 5h 12% (35m)  7d 30%' "$(zai)" 'minutes to the reset'
echo "$now $((now - 60)) 12 30 $((now + 240 * 60 - 5))" > "$cache"
expect_text 'shop  Opus  Z.ai 5h 12% (4h)  7d 30%' "$(zai)" 'hours to the reset'
echo "$now $((now - 60)) 12 30 $((now + 252 * 60 - 5))" > "$cache"
expect_text 'shop  Opus  Z.ai 5h 12% (4h12m)  7d 30%' "$(zai)" 'hours and minutes'
echo "$now $((now - 60)) 12 30 0 $((now + 302400))" > "$cache"
expect_match 'shop  Opus  Z.ai 5h 12%  7d 30% -20% (3d1?h)' "$(zai)" 'its week, like any other'
echo "$((now - 120)) $((now - 90)) 12 30 0 $((now + 302400))" > "$cache"
expect_match 'shop  Opus  Z.ai 5h 12%  7d 30% -20% (3d1?h)' "$(zai)" 'while it is fetched again'
expect_soon '12 30 4102444800 4102444800' 'which comes' cut -d ' ' -f 3- "$cache"
echo "$now $((now - 60)) 12 30 0" > "$cache"
expect_text 'shop  Opus  Z.ai 5h 12%  7d 30%' "$(zai)" 'an idle window'
echo "$now $((now - 3700)) 12 30 0" > "$cache"
expect_text 'shop  Opus' "$(zai)" 'usage over an hour old'
echo "$now $((now - 60)) 12 30.5 0 $((now + 302400))" > "$cache"
expect_text 'shop  Opus' "$(zai)" 'a cache with a decimal, from before'
expect_soon '12 30 4102444800 4102444800' 'is fetched again' cut -d ' ' -f 3- "$cache"
echo "$now junk" > "$cache"
expect_text 'shop  Opus' "$(zai)" 'a broken cache'

report
