#!/bin/bash
# AC-24: a system group other than GID 0 can be renamed and deleted
. "$(dirname "$0")/helpers.sh"
groupadd -g 900 wheel
open_wheel() {
  go_groups
  step "$T_GROUPS" pick "[system]"
  step "$T_GROUPS" pick wheel
}
CASE="rename"
open_wheel
step " wheel (GID 900) " pick Rename
step " Rename group wheel " type admins
step " Change wheel? " yes
step " admins (GID 900) " cancel
leave_groups
run_luser
assert_summarised
assert_eq "$(gr admins 3)" 900 "GID kept"

CASE="delete"
new_run
go_groups
step "$T_GROUPS" pick "[system]"
step "$T_GROUPS" pick admins
step " admins (GID 900) " pick Delete
step " Delete group admins? " yes
leave_groups
run_luser
assert_summarised
assert_no_group admins
pass
