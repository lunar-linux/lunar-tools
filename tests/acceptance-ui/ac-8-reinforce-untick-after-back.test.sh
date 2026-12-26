#!/bin/bash
# AC-8: groups unticked after Back from the summary are not added
. "$(dirname "$0")/helpers.sh"
go_users
step "$T_USERS" pick "[new]"
fill "$T_ADD" Username=carol Password=Sekret-1 "Repeat password=Sekret-1"
step " Groups for carol " check "+audio +users"
step " Create user carol? " cancel
step " Groups for carol " check "-*"
step " Create user carol? " yes; summary=$STEP
step " carol (UID 1002, group carol) " cancel
leave_users
run_luser
assert_summarised
assert_no_text $summary "-G"
assert_eq "$(supp carol)" "" "no supplementary groups"
pass
