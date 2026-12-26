#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-19: unrecognised lines are listed and can be fixed or removed
BAD="ssh-dss AAAAB3NzaC1kc3MAAACBAJabcdefghijklmnopqrstuvwxyz0123456789 old@host"
[ "${#BAD}" -gt 40 ] || fail "test fixture: line too short"

CASE="list and delete"
put_keys "$ED1 a" "$BAD"
open_keys
step "$T_KEYS" pick 2; list=$STEP
step "$(t_keymenu 2)" pick Delete
step "$T_CONFIRM" yes; confirm=$STEP
close_keys
run_luser
assert_keylist "$list" "ssh-ed25519  a" "[invalid] ${BAD:0:40}"
assert_contains "$(dlg "$confirm" norm)" "Delete this line for alice?" "confirmation question"
assert_lines "$AK" "$ED1 a"

CASE="edit"
put_keys "$ED1 a" "$BAD"
new_run
open_keys
key_action 2 Edit
step "$(t_edit 2)" typed "$ED2 b"; box=$STEP
close_keys
run_luser
assert_init "$box" "$BAD"
assert_lines "$AK" "$ED1 a" "$ED2 b"

CASE="add leaves the invalid line"
put_keys "$ED1 a" "$BAD"
new_run
open_keys
add_box "$ED2 b"
close_keys
run_luser
assert_lines "$AK" "$ED1 a" "$BAD" "$ED2 b"

pass
