#!/bin/bash
# AC-38: Enable says that the old password returns
. "$(dirname "$0")/helpers.sh"
set_password alice Old-pass1
H=$(sh_ alice 2)
save_state
T=" alice (UID 1000, group alice) "
ENA=" Enable login for alice? "
MENU=" Login for alice "
OLD="The old password will work again, even if it was locked before."

# set_state FIELD EXPIRY: alice's shadow entry
set_state() {
  restore_state; new_run
  usermod -p "$1" alice
  usermod -e "$2" alice
}

# refuse PASSWORD-TEXT LOGIN-TEXT: show the Enable summary and say No
refuse() {
  before=$(snapshot)
  open_user alice
  step "$T" pick Login; screen=$STEP
  [ "$2" != "password locked, SSH keys work" ] || step "$MENU" pick Enable
  step "$ENA" no; sum=$STEP
  opt "$MENU" cancel
  close_user alice
  run_luser
  assert_row $screen Password "$1"
  assert_row $screen Login "$2"
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
}

CASE="password locked, not disabled"
set_state "!$H" ""
refuse locked "password locked, SSH keys work"
assert_text $sum "$OLD"

CASE="disabled with a locked password"
set_state "!$H" 1970-01-02
refuse locked disabled
assert_text $sum "$OLD"

for f in '!' '*' 'x' '!!' '!*' '!x'; do
  CASE="disabled, password none ($f)"
  set_state "$f" 1970-01-02
  refuse none disabled
  assert_no_text $sum "The old password will work again"
done

CASE="accepted: the old password works again"
set_state "!$H" 1970-01-02
open_user alice
step "$T" pick Login
step "$ENA" yes; sum=$STEP
step "$T" cancel
leave_users
run_luser
assert_text $sum "$OLD"
assert_summarised
assert_cmds "usermod -U -e '' alice"
assert_password alice Old-pass1
pass
