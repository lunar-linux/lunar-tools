#!/bin/bash
# AC-7: a blank password with a filled repeat is a mismatch
. "$(dirname "$0")/helpers.sh"
save_state
go_users
step "$T_USERS" pick "[new]"
fill "$T_ADD" Username=carol Password= "Repeat password=Sekret-1"
step "$T_ERR" ok; err=$STEP
step "$T_ADD" cancel
leave_users
before=$(snapshot)
run_luser
assert_error $err "Passwords did not match, please enter again."
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing may be created"
pass
