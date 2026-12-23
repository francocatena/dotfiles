#!/bin/sh
# Run every test at the same time, or only the ones named:
#
#   test/run.sh [NAME...]    test/run.sh windows word

cd "$(dirname "$0")" || exit 1

if [ "$#" -eq 0 ]; then
  for file in *.sh *.test.ts; do
    case $file in
      helper.sh|run.sh) ;;
      *) set -- "$@" "${file%%.*}" ;;
    esac
  done
fi

results=$(mktemp -d)
trap 'rm -rf "$results"' EXIT

for name; do
  {
    if [ -f "$name.test.ts" ]; then bun test "./$name.test.ts"; else "./$name.sh"; fi
    echo $? > "$results/$name.status"
  } > "$results/$name" 2>&1 &
done
wait

status=0

for name; do
  echo "== $name"
  cat "$results/$name"
  [ "$(cat "$results/$name.status")" = 0 ] || status=1
done

exit $status
