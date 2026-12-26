#!/bin/bash
# AC-11: edits taken back after an Error are not applied
. "$(dirname "$0")/helpers.sh"
F=" Details for alice "
open_user alice
step " alice (UID 1000, group alice) " pick Details
fill "$F" Username=alicia "Full name=a:b"
step "$T_ERR" ok
fill "$F" Username=alice "Full name=Alice Jones"
step " Change alice? " yes
step " alice (UID 1000, group alice) " cancel
leave_users
run_luser
assert_cmds 'usermod -c Alice\ Jones alice'
assert_summarised
assert_no_user alicia
assert_eq "$(pw alice 5)" "Alice Jones" "full name"
pass
