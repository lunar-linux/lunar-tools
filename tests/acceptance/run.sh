#!/bin/bash
# Run the tests of luser, each file in a fresh container:
#
#   bash tests/acceptance/run.sh            all tests
#   bash tests/acceptance/run.sh FILE...    only these files
#
# JOBS sets how many run at the same time (4 by default). With one file its
# output is shown; with more, one line per file and the output of failures.
root=$(cd "$(dirname "$0")/../.." && pwd) || exit 1

export COPYFILE_DISABLE=1   # no AppleDouble files from macOS tar

# run_file FILE: a path below the root of the repository
run_file() {
  tar -C "$root" -cf - prog tests | docker run --rm -i --tmpfs /small:size=64k,mode=755 lunar-tools-test \
    bash -c 'mkdir /src && tar -C /src -xf - && exec bash "/src/$1" </dev/null' _ "$1"
}

# Used below, to run one of many files
if [ "$1" = "--report" ]; then
  if output=$(run_file "$2" 2>&1); then
    printf 'PASS %s\n' "$2"
    echo "$2" >> "$RESULTS"
  else
    printf 'FAIL %s\n%s\n' "$2" "$output"
    exit 1
  fi
  exit 0
fi

files=()
if [ $# -eq 0 ]; then
  for file in "$root"/tests/luser-*.sh "$root"/tests/acceptance*/ac-*.test.sh; do
    files+=("${file#"$root"/}")
  done
fi
for file in "$@"; do
  path=$(cd "$(dirname "$file")" 2>/dev/null && pwd)/${file##*/}
  case $path in
    "$root"/tests/*) [ -f "$path" ] ;;
    *) false ;;
  esac || { echo "$0: no such test: $file" >&2; exit 2; }
  files+=("${path#"$root"/}")
done

docker build -q -t lunar-tools-test "$root/tests/acceptance" >/dev/null || exit 1

if [ ${#files[@]} -eq 1 ]; then
  run_file "${files[0]}"
  exit
fi

# The files that passed. Output of several files can get mixed on the screen.
RESULTS=$(mktemp) || exit 1
export RESULTS
trap 'rm -f "$RESULTS"' EXIT
printf '%s\0' "${files[@]}" |
  xargs -0 -P "${JOBS:-4}" -n 1 bash "$root/tests/acceptance/run.sh" --report
passed=$(grep -c . "$RESULTS")
echo "$passed of ${#files[@]} passed"
[ "$passed" -eq ${#files[@]} ]
