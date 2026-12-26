#!/bin/bash
# Run one acceptance test in a fresh container: bash tests/acceptance/run.sh FILE
root=$(cd "$(dirname "$0")/../.." && pwd) || exit 1
[ $# -eq 1 ] || { echo "usage: $0 FILE" >&2; exit 2; }
file=${1#"$root"/}

export COPYFILE_DISABLE=1   # no AppleDouble files from macOS tar
docker build -q -t lunar-tools-test "$root/tests/acceptance" >/dev/null || exit 1

cd "$root" || exit 1
tar -cf - prog tests | docker run --rm -i --tmpfs /small:size=64k,mode=755 lunar-tools-test \
  bash -c 'mkdir /src && tar -C /src -xf - && exec bash "/src/$1" </dev/null' _ "$file"
