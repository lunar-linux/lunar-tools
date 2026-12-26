#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-4: added keys go at the end and other content is kept
put_raw "# my keys"$'\n\n'"$ED1 a"
open_keys
add_box "$ED2 b"
close_keys
run_luser
assert_lines "$AK" "# my keys" "" "$ED1 a" "$ED2 b"

pass
