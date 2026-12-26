#!/bin/bash
# AC-16: the Disable summary warns about SSH keys for every password state
. "$(dirname "$0")/helpers.sh"
T=" alice (UID 1000, group alice) "
save_state
for f in '!' '*' ''; do
  CASE="password field '$f'"
  restore_state; new_run
  usermod -p "$f" alice
  open_user alice
  step "$T" pick Login
  step " Disable login for alice? " no; sum=$STEP
  step "$T" cancel
  leave_users
  run_luser
  assert_text $sum "This also blocks SSH keys."
  assert_no_cmds
done
pass
