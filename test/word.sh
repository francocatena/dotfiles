#!/bin/sh
# Tests for bin/word, its two sources, the clipboard and the browser stood in for

# shellcheck source=test/helper.sh
. "$(dirname "$0")/helper.sh"

stub curl <<'SH'
case $* in
  *translate.googleapis.com*) cat "$HOME/translation" ;;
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
expect_match '*word: no translation' "$(word house)" 'the translation fails'
expect_text 'usage: word WORD...' "$(word)" 'no word'

report
