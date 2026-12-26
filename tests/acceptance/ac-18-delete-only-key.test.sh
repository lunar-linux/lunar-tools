#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-18: deleting the only key keeps the file
delete_first() {
  new_run
  open_keys
  key_action 1 Delete
  step "$T_CONFIRM" yes
  close_keys
  run_luser
  [ -f "$AK" ] || fail "authorized_keys no longer exists"
  assert_stat "$AK" "600 alice:alice"
}
CASE="only the key"
put_keys "$ED1 a"
delete_first
assert_content "$AK" ""

CASE="comment and key"
put_keys "# note" "$ED1 a"
delete_first
assert_lines "$AK" "# note"

pass
