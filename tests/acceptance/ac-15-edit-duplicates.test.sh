#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-15: duplicate rules in Edit
CASE="key 2 edited to ED1"
put_keys "$ED1 a" "$ED2 b"
before=$(snap "$SSHDIR")
open_keys
key_action 2 Edit
step "$(t_edit 2)" typed "$ED1 x"
step "$T_ERR" msg; err=$STEP
step "$(t_edit 2)" cancel
close_keys
run_luser
assert_msg "$err" "This key is already in the list (a)."
assert_eq "$(snap "$SSHDIR")" "$before" "authorized_keys unchanged"

save() { # save NEW_LINE: edit key 2
  new_run
  open_keys
  key_action 2 Edit
  step "$(t_edit 2)" typed "$1"
  close_keys
  run_luser
}
for new in "$ED2 renamed" "no-pty $ED2 b"; do
  CASE="key 2 edited to '$new'"
  put_keys "$ED1 a" "$ED2 b"
  save "$new"
  assert_lines "$AK" "$ED1 a" "$new"
done

CASE="file already holds the same key twice"
put_keys "$ED1 a" "$ED1 b"
save "$ED1 c"
assert_lines "$AK" "$ED1 a" "$ED1 c"

pass
