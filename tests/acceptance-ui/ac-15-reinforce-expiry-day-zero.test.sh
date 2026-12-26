#!/bin/bash
# AC-15: an expiry date of day 0 is in the past
. "$(dirname "$0")/helpers.sh"
T=" alice (UID 1000, group alice) "
set_password alice Old-pass1
usermod -e 1970-01-01 alice
assert_eq "$(sh_ alice 8)" 0 "setup: expiry is day 0"
open_user alice
step "$T" cancel; screen=$STEP
leave_users
run_luser
assert_row $screen Password set
assert_row $screen Login disabled
assert_no_cmds
pass
