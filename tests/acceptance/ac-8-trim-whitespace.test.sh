#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-8: surrounding whitespace is removed, inner spaces kept
reset_ssh
open_keys
add_box "  $ED1 alice  smith  "
close_keys
run_luser
assert_lines "$AK" "$ED1 alice  smith"

pass
