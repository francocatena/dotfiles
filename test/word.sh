#!/bin/sh
# Tests for bin/word, its two sources, the clipboard and the browser stood in for

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

stub curl <<'SH'
case $* in
  *translate.googleapis.com*)
    [ -e "$HOME/blocked" ] && { echo 'curl: (22) The requested URL returned error: 429' >&2; exit 22; }
    cat "$HOME/translation"
    ;;
  *en.wiktionary.org*)
    [ -e "$HOME/wiktionary" ] || { echo 'curl: (6) Could not resolve host' >&2; exit 6; }
    cat "$HOME/wiktionary"
    ;;
  *books.google.com*) cat "$HOME/ngrams" ;;
esac
SH

stub pbcopy <<'SH'
cat > "$HOME/clipboard"
SH

stub open <<'SH'
echo "$1" > "$HOME/opened"
SH

# source_says TRANSLATION FREQUENCY: what the sources answer, the frequency as
# a fraction, or empty for none
source_says() {
  rm -f "$home/clipboard" "$home/opened"
  printf '[[["%s","x"]]]' "$1" > "$home/translation"

  if [ -n "$2" ]; then
    printf '[{"type":"EXPANSION","timeseries":[1]},{"type":"CASE_INSENSITIVE","timeseries":[%s,%s]}]' \
      "$2" "$2" > "$home/ngrams"
  else
    echo '[]' > "$home/ngrams"
  fi
}

word() { bin/word "$@" 2>&1; }

source_says ruinas 4e-7
expect_text 'shambles (ruinas, 0,4 por millón)' "$(word shambles)" 'a word'
expect_text 'shambles (ruinas, 0,4 por millón)' "$(cat "$home/clipboard")" 'in the clipboard'
expect_text 'https://keep.google.com/' "$(cat "$home/opened")" 'Keep opens'

WORD_LIST_URL=https://example.com/list word shambles > /dev/null
expect_text 'https://example.com/list' "$(cat "$home/opened")" 'or your list'

for pair in 1.93e-4:193 4.2e-6:4,2 4.5e-7:0,45 3.1e-9:0,0031; do
  source_says casa "${pair%%:*}"
  expect_text "house (casa, ${pair#*:} por millón)" "$(word house)" "a frequency of ${pair%%:*}"
done

source_says 'por cierto' ''
expect_text 'by the way (por cierto)' "$(word by the way)" 'no frequency'

source_says asdfg ''
expect_text 'word: nothing found for asdfg' "$(word asdfg)" 'a typo'
expect_text no "$([ -e "$home/clipboard" ] || [ -e "$home/opened" ] || echo no)" 'saves nothing'

: > "$home/translation"
echo 'not json' > "$home/translation"
expect_match '*word: no translation for house' "$(word house)" 'the translation fails'

# Google refuses: Wiktionary, its page of translations first
source_says '' 4e-7
touch "$home/blocked"
# wiktionary MAIN TRANSLATIONS: the text of its two pages
wiktionary() {
  jq -n --arg main "$1" --arg more "$2" '{query: {pages: [
    {title: "house", revisions: [{slots: {main: {content: $main}}}]},
    if $more == "" then {title: "house/translations", missing: true}
    else {title: "house/translations", revisions: [{slots: {main: {content: $more}}}]} end]}}' > "$home/wiktionary"
}
wiktionary '* Spanish: {{t+|es|albergar}}
* Spanish: {{tt|es|alojar}}
* French: {{t+|fr|loger}}' '* Spanish: {{tt+|es|casa|f}}, {{t|es|morada|f}}
* Spanish: {{t|es|casa|f}}
* Spanish: {{t|es|[[casa|casa]] [[de]] [[comercio]]|f}}'
expect_text 'house (casa, casa de comercio, albergar, 0,4 por millón)' "$(word house)" 'when blocked, Wiktionary, and no curl error'
wiktionary '* Spanish: {{t+|es|ruinas}}' ''
expect_text 'shambles (ruinas, 0,4 por millón)' "$(word shambles)" 'a single page'
echo '{"query":{"pages":[{"title":"asdfg","missing":true}]}}' > "$home/wiktionary"
rm -f "$home/clipboard" "$home/opened"
expect_text 'word: no translation for asdfg' "$(word asdfg)" 'neither has it'
rm "$home/wiktionary"
expect_match '*Could not resolve host*word: no translation for house' "$(word house)" 'neither answers: it says why'
expect_text no "$([ -e "$home/clipboard" ] || [ -e "$home/opened" ] || echo no)" 'and saves nothing'
expect_text 'usage: word WORD...' "$(word)" 'no word'

report
