#!/bin/bash
# AC-11: Details
. "$(dirname "$0")/helpers.sh"
usermod -c "Alice Smith,101,555-1,555-2,info" alice
save_state
T=" alice (UID 1000, group alice) "
F=" Details for alice "
BAD_HOME="The home directory must be a full path starting with / and can't contain a colon."
BAD_FULL="The full name can't contain a colon or a comma."

# change FULLNAME: accept the summary, only the full name changes
change() {
  CASE="full name '$1'"
  restore_state; new_run
  local others
  others=$(snapshot | grep -v '^alice:x:')
  open_user alice
  step "$T" pick Details
  fill "$F" "Full name=$1"; form=$STEP
  step " Change alice? " yes
  step "$T" cancel; screen=$STEP
  leave_users
  run_luser
  assert_summarised
  assert_fields $form Username "Full name" "Home directory"
  assert_field $form Username alice
  assert_field $form "Full name" "Alice Smith"
  assert_field $form "Home directory" /home/alice
  assert_eq "$(getent passwd alice)" "alice:x:1000:1000:$1,101,555-1,555-2,info:/home/alice:/bin/bash" "passwd entry"
  assert_eq "$(snapshot | grep -v '^alice:x:')" "$others" "nothing else changes"
  assert_cursor $screen Details
}
change "Alice Jones"
assert_row $screen Details "Alice Jones, /home/alice"
change ""

CASE="OK without a change"
restore_state; new_run
before=$(snapshot)
open_user alice
step "$T" pick Details
step "$F" ok
close_user alice
run_luser
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing changes"

# bad Field MESSAGE VALUE
bad() {
  CASE="$1='$3'"
  restore_state; new_run
  local before
  before=$(snapshot)
  open_user alice
  step "$T" pick Details
  fill "$F" "$1=$3"
  step "$T_ERR" ok; err=$STEP
  step "$F" cancel; again=$STEP
  close_user alice
  run_luser
  assert_error $err "$2"
  assert_field $again "$1" "$3"
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
}
bad Username "The username can't be empty." ""
bad "Home directory" "$BAD_HOME" ""
bad "Home directory" "$BAD_HOME" "srv/x"
bad "Home directory" "$BAD_HOME" "/a:b"
bad "Full name" "$BAD_FULL" "a:b"
bad "Full name" "$BAD_FULL" "Smith, Alice"
pass
