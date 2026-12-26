#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-34: Edit trims like Add
CASE="changed"
put_raw "$ED1 a"$'\r\n'
open_keys
key_action 1 Edit
step "$(t_edit 1)" typed "  $ED1 b  "; box=$STEP
close_keys
run_luser
assert_init "$box" "$ED1 a"
assert_lines "$AK" "$ED1 b"

CASE="OK without a change"
reset_ssh
put_raw "$ED1 a"$'\r\n'
before=$(snap "$AK")
new_run
open_keys
key_action 1 Edit
step "$(t_edit 1)" keep; box=$STEP
close_keys
run_luser
assert_init "$box" "$ED1 a"
assert_content "$AK" "$ED1 a"$'\r\n'
assert_eq "$(snap "$AK")" "$before" "authorized_keys unchanged"

pass
