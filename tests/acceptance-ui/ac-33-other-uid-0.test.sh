#!/bin/bash
# AC-33: Other accounts with UID 0
. "$(dirname "$0")/helpers.sh"
useradd -o -u 0 -g 0 -d /home/toor -m -s /bin/bash toor
save_state
T=" toor (UID 0, group root) "

start() {
  restore_state; new_run
  before=$(snapshot)
  go_users
  step "$T_USERS" pick "[system]"   # toor is reachable whether or not it is listed by default
  step "$T_USERS" pick toor
}
# refused MESSAGE: the Error, then back out
refused() {
  step "$T_ERR" ok; err=$STEP
  opt " Details for toor " cancel
  step "$T" cancel
  leave_users
  run_luser
  assert_error "$err" "$1"
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
}

CASE="rename"
start
step "$T" pick Details
fill " Details for toor " Username=toor2
refused "toor can't be renamed."

for state in "as created" "with a password" "with a locked password"; do
  CASE="login, $state"
  restore_state
  if [ "$state" != "as created" ]; then
    set_password toor Old-pass1
    [ "$state" != "with a locked password" ] || usermod -p "!$(sh_ toor 2)" toor
  fi
  save_state
  start
  step "$T" pick Login
  refused "toor can't be disabled."
done

CASE="delete"
start
step "$T" pick Delete
refused "toor can't be deleted."
pass
