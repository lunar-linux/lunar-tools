#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-12: edit replaces the line in place
put_keys "$ED1 a" "# note" "$RSA1 b"
open_keys
key_action 1 Edit
step "$(t_edit 1)" typed "$ED2 new"; box=$STEP
close_keys
run_luser
assert_init "$box" "$ED1 a"
assert_lines "$AK" "$ED2 new" "# note" "$RSA1 b"

pass
