#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-17: delete removes only the selected line
put_keys "# top" "$ED1 a" "$ED1 b" "$RSA1 c"
open_keys
key_action 2 Delete
step "$T_CONFIRM" yes
close_keys
run_luser # a message box would be an unscripted dialog
assert_lines "$AK" "# top" "$ED1 a" "$RSA1 c"

pass
