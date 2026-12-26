#!/bin/bash
# AC-24: Rename and delete a group
. "$(dirname "$0")/helpers.sh"
groupadd -g 1004 devs
usermod -aG devs alice
usermod -aG devs bob
save_state
G=" devs (GID 1004) "
R=" Rename group devs "
Q=" Delete group devs? "
BAD="Not a valid group name. Use at most 32 lowercase letters, digits, - and _, starting with a letter or _."
begin() { restore_state; new_run; }

CASE="rename"
begin
open_group devs
step "$G" pick Rename
step "$R" type ops; input=$STEP
step "*" yes
opt " ops (GID 1004) " cancel
leave_groups
run_luser
assert_summarised
assert_eq "$(dlg $input type)" inputbox "input dialog"
assert_eq "$(dlg $input init)" devs "filled with the current name"
assert_no_group devs
assert_eq "$(gr ops 3)" 1004 "GID kept"
assert_eq "$(members ops)" alice,bob "members kept"

# refused NAME MESSAGE
refused() {
  CASE="rename to '$1'"
  begin
  local before
  before=$(snapshot)
  open_group devs
  step "$G" pick Rename
  step "$R" type "$1"
  step "$T_ERR" ok; err=$STEP
  step "$R" cancel; again=$STEP
  step "$G" cancel
  leave_groups
  run_luser
  assert_error $err "$2"
  assert_eq "$(dlg $again init)" "$1" "typed text kept"
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
}
refused "" "The group name can't be empty."
refused audio "Group audio already exists."
for n in Bad 1abc "a b" -x abcdefghijklmnopqrstuvwxyz0123456; do
  refused "$n" "$BAD"
done

CASE="delete"
begin
open_group devs
step "$G" pick Delete
step "$Q" yes; q=$STEP
step "$T_GROUPS" cancel; list=$STEP
step "$T_MAIN" cancel
run_luser
assert_summarised
assert_eq "$(dlg $q defaultno)" yes "No preselected"
assert_no_group devs
tags $list | grep -qx devs && fail "devs still listed"

CASE="delete, No"
begin
before=$(snapshot)
open_group devs
step "$G" pick Delete
step "$Q" no; q=$STEP
step "$G" cancel
leave_groups
run_luser
assert_eq "$(dlg $q defaultno)" yes "No preselected"
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing changes"

# cannot_delete GROUP MESSAGE [system]
cannot_delete() {
  local before title
  before=$(snapshot)
  title=$(t_group "$1")
  go_groups
  [ "${3-}" != system ] || step "$T_GROUPS" pick "[system]"
  step "$T_GROUPS" pick "$1"
  step "$title" pick Delete
  opt " Delete group $1? " yes
  step "$T_ERR" ok; err=$STEP
  opt "$title" cancel
  leave_groups
  run_luser
  assert_error $err "$2"
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
}
CASE="primary group of one user"
begin
cannot_delete alice "alice is the primary group of alice. Change their primary group first."

CASE="primary group of several users"
begin
useradd -m -g devs dave
useradd -m -g devs carol
cannot_delete devs "devs is the primary group of carol, dave. Change their primary group first."

CASE="delete GID 0"
begin
cannot_delete root "This group can't be deleted." system

CASE="rename GID 0"
begin
before=$(snapshot)
go_groups
step "$T_GROUPS" pick "[system]"
step "$T_GROUPS" pick root
step " root (GID 0) " pick Rename
opt " Rename group root " type admin
step "$T_ERR" ok; err=$STEP
opt " Rename group root " cancel
opt " root (GID 0) " cancel
leave_groups
run_luser
assert_error $err "This group can't be renamed."
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing changes"
pass
