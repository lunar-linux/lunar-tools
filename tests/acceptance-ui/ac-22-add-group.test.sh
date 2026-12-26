#!/bin/bash
# AC-22: Add a group
. "$(dirname "$0")/helpers.sh"
save_state
BAD="Not a valid group name. Use at most 32 lowercase letters, digits, - and _, starting with a letter or _."

# add NAME [system]
add() {
  new_run
  go_groups
  if [ "${2-}" = system ]; then
    step "$T_GROUPS" pick "[system]"
    step "$T_GROUPS" pick "[new system]"
  else
    step "$T_GROUPS" pick "[new]"
  fi
  step "$T_ADDGRP" type "$1"; input=$STEP
  step " Create group $1? " yes; sum=$STEP
  step "re: $1 \\(GID [0-9]+\\) " cancel; screen=$STEP
  leave_groups
  run_luser
  assert_summarised
  assert_eq "$(dlg $input type)" inputbox "input dialog"
  local gid
  gid=$(gr "$1" 3)
  [ -n "$gid" ] || fail "group $1 was not created"
  assert_eq "$(dlg $screen title)" " $1 (GID $gid) " "group screen title"
  assert_menu $screen " $1 (GID $gid) " Members Rename Delete
  assert_eq "$(gr "$1" 4)" "" "no members"
}

for n in ops _a-1 abcdefghijklmnopqrstuvwxyz012345; do
  CASE="add $n"
  restore_state
  add "$n"
  [ "$(gr "$n" 3)" -ge 1000 ] || fail "GID below GID_MIN"
done

CASE="system group"
restore_state
add ops system
[ "$(gr ops 3)" -lt 1000 ] || fail "GID not below GID_MIN"

# refused NAME MESSAGE
refused() {
  CASE="name '$1'"
  restore_state; new_run
  [ "$1" != ops ] || groupadd ops
  local before
  before=$(snapshot)
  go_groups
  step "$T_GROUPS" pick "[new]"
  step "$T_ADDGRP" type "$1"
  step "$T_ERR" ok; err=$STEP
  step "$T_ADDGRP" cancel; again=$STEP
  leave_groups
  run_luser
  assert_error $err "$2"
  assert_eq "$(dlg $again init)" "$1" "typed text kept"
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
}
refused "" "The group name can't be empty."
refused ops "Group ops already exists."
for n in Bad 1abc "a b" -x abcdefghijklmnopqrstuvwxyz0123456; do
  refused "$n" "$BAD"
done
pass
