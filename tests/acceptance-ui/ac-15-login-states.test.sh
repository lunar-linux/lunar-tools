#!/bin/bash
# AC-15: Password and login states
. "$(dirname "$0")/helpers.sh"
T=" alice (UID 1000, group alice) "
set_password alice Old-pass1
H=$(sh_ alice 2)
case $H in '$y$'*) ;; *) fail "setup: hash is $H" ;; esac
save_state

# state FIELD EXPIRY PASSWORD LOGIN
state() {
  CASE="field '$1' expiry '${2:-none}'"
  restore_state; new_run
  usermod -p "$1" alice
  usermod -e "$2" alice
  assert_eq "$(sh_ alice 2)" "$1" "setup of the password field"
  open_user alice
  step "$T" cancel; screen=$STEP
  leave_users
  run_luser
  assert_row $screen Password "$3"
  assert_row $screen Login "$4"
  assert_no_cmds
}
state "$H"  ""                              set    "enabled"
state "$H"  "$(date -d tomorrow +%F)"       set    "enabled"
state "$H"  "$(date +%F)"                   set    "disabled"
state "!$H" ""                              locked "password locked, SSH keys work"
for f in '!' '*' x '!!' '!*' '!x'; do
  state "$f" ""                             none   "only SSH keys"
done
state ""    ""                              empty  "enabled"
state "!$H" 1970-01-02                      locked "disabled"
state "!"   1970-01-02                      none   "disabled"
state ""    1970-01-02                      empty  "disabled"
state "$H"  1970-01-02                      set    "disabled"
pass
