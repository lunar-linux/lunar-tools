#!/bin/bash
# AC-14: Password
. "$(dirname "$0")/helpers.sh"
set_password alice Old-pass1
save_state
T=" alice (UID 1000, group alice) "
F=" Password for alice "
NEW='New pass:1$x'

# set_it: two equal passwords, no summary
set_it() {
  new_run
  open_user alice
  step "$T" pick Password
  fill "$F" "New password=$NEW" "Repeat password=$NEW"; form=$STEP
  step "$T" cancel; screen=$STEP
  leave_users
  run_luser
  assert_fields $form "New password" "Repeat password"
  assert_field $form "New password" ""
  assert_field $form "Repeat password" ""
  assert_password alice "$NEW"
  assert_no_secret "$NEW"
  assert_cursor $screen Password
}

CASE="set"
restore_state
set_it
assert_row $screen Password set
assert_no_text $form "is disabled"
assert_eq "$(sh_ alice 8)" "" "no expiry"

CASE="locked password"
restore_state
usermod -L alice
set_it
assert_row $screen Password set
assert_row $screen Login enabled

CASE="disabled account"
restore_state
usermod -L -e 1 alice
set_it
assert_text $form "alice is disabled. Enable the login to let them in."
assert_eq "$(sh_ alice 8)" 1 "account stays expired"
assert_row $screen Login disabled

# refused MESSAGE NEW REPEAT
refused() {
  CASE="'$2' '$3'"
  restore_state; new_run
  local before
  before=$(snapshot)
  open_user alice
  step "$T" pick Password
  fill "$F" "New password=$2" "Repeat password=$3"
  step "$T_ERR" ok; err=$STEP
  step "$F" cancel; again=$STEP
  close_user alice
  run_luser
  assert_error $err "$1"
  assert_field $again "New password" ""
  assert_field $again "Repeat password" ""
  [ -z "$2" ] || assert_no_secret "$2"
  [ -z "$3" ] || assert_no_secret "$3"
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
}
refused "Passwords did not match, please enter again." Sekret-1 Sekret-2
refused "Passwords did not match, please enter again." Sekret-1 ""
refused "The password can't be empty." "" ""
pass
