#!/bin/bash
# AC-19: Primary group
. "$(dirname "$0")/helpers.sh"
groupadd -r wheel
usermod -G audio,wheel alice
save_state
T=" alice (UID 1000, group alice) "
M=" Primary group for alice "

CASE="change to users"
open_user alice
step "$T" pick "Primary group"
step "$M" pick users; menu=$STEP
step "*" yes; sum=$STEP
step " alice (UID 1000, group users) " cancel; screen=$STEP
leave_users
run_luser
assert_summarised
# shellcheck disable=SC2046
assert_menu $menu "$M" $(cut -d: -f1 /etc/group | sort)
assert_cursor $menu alice
assert_text $sum users
assert_eq "$(id -gn alice)" users "primary group"
assert_eq "$(supp alice)" audio,wheel "supplementary groups unchanged"
assert_row $screen "Primary group" users
assert_cursor $screen "Primary group"

CASE="choose the current one"
restore_state; new_run
before=$(snapshot)
open_user alice
step "$T" pick "Primary group"
step "$M" pick alice
close_user alice
run_luser
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing changes"
pass
