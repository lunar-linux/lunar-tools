#!/bin/bash
# AC-2: No/Back and Esc on every summary return to the dialog shown just before
# it, with what was typed or ticked still there, and nothing is changed.
# (The summaries of adding a user are covered by AC-8.)
. "$(dirname "$0")/helpers.sh"
usermod -c "Alice Smith" alice
set_password alice Old-pass1
groupadd -g 1004 devs
usermod -aG devs alice
save_state
T=" alice (UID 1000, group alice) "
G=" devs (GID 1004) "
DETAILS=" Details for alice "
SHELLS=" Shell for alice "
CUSTOM=" Custom shell for alice "
PRIMARY=" Primary group for alice "
GROUPSBOX=" Groups for alice "
OTHER=" Other info for alice "
LOGIN=" Login for alice "
MEMBERS=" Members of devs "
RENAME=" Rename group devs "
DELETE=" Delete alice "

# B is how the summary is left: "no" (No/Back, exit 1) or "escq" (Esc, exit 255)
begin() { # begin NAME
  CASE="$1, $B"
  restore_state; new_run
}
user() { open_user alice; step "$T" pick "$1"; }
group() { open_group devs; step "$G" pick "$1"; }
# finish: run, then check that nothing happened
finish() {
  local before
  before=$(snapshot)
  run_luser
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing may change"
}
sorted_ticks() { ticked "$1" | tr ' ' '\n' | sed '/^$/d' | sort | tr '\n' ' '; }

for B in no escq; do
  begin "details"
  user Details
  fill "$DETAILS" "Full name=Other Name"
  step " Change alice? " $B
  step "$DETAILS" cancel; form=$STEP
  close_user alice
  finish
  assert_field $form Username alice
  assert_field $form "Full name" "Other Name"
  assert_field $form "Home directory" /home/alice

  for answer in yes no; do
    begin "details after Move the files? $answer"
    user Details
    fill "$DETAILS" "Home directory=/srv/alice"
    step " Move the files? " $answer
    step " Change alice? " $B
    step "$DETAILS" cancel; form=$STEP
    close_user alice
    finish
    assert_field $form "Home directory" /srv/alice
  done

  begin "shell from the list"
  user Shell
  step "$SHELLS" pick /bin/sh
  step "*" $B
  step "$SHELLS" cancel
  close_user alice
  finish

  begin "custom shell"
  user Shell
  step "$SHELLS" pick "[custom]"
  step "$CUSTOM" type /bin/dash
  step "*" $B
  step "$CUSTOM" cancel; input=$STEP
  step "$SHELLS" cancel
  close_user alice
  finish
  assert_eq "$(dlg $input init)" /bin/dash "typed shell kept"

  begin "primary group"
  user "Primary group"
  step "$PRIMARY" pick users
  step "*" $B
  step "$PRIMARY" cancel
  close_user alice
  finish

  begin "groups of a user"
  user Groups
  step "$GROUPSBOX" check "+audio -devs"
  step "*" $B
  step "$GROUPSBOX" cancel; list=$STEP
  close_user alice
  finish
  assert_eq "$(sorted_ticks $list)" "audio " "ticks kept"

  begin "other info"
  user "Other info"
  fill "$OTHER" Room=202 "Other=some text"
  step "*" $B
  step "$OTHER" cancel; form=$STEP
  close_user alice
  finish
  assert_field $form Room 202
  assert_field $form "Work phone" ""
  assert_field $form Other "some text"

  begin "disable login"
  user Login
  step " Disable login for alice? " $B
  close_user alice
  finish

  begin "enable login"
  usermod -L -e 1 alice
  user Login
  step " Enable login for alice? " $B
  close_user alice
  finish

  for act in Enable Disable; do
    begin "$act through the menu of a locked password"
    usermod -L alice
    user Login
    step "$LOGIN" pick $act
    step " $act login for alice? " $B
    step "$LOGIN" cancel
    close_user alice
    finish
  done

  begin "group members"
  group Members
  step "$MEMBERS" check "+bob"
  step "*" $B
  step "$MEMBERS" cancel; list=$STEP
  step "$G" cancel
  leave_groups
  finish
  assert_eq "$(sorted_ticks $list)" "alice bob " "ticks kept"

  begin "group rename"
  group Rename
  step "$RENAME" type ops
  step "*" $B
  step "$RENAME" cancel; input=$STEP
  step "$G" cancel
  leave_groups
  finish
  assert_eq "$(dlg $input init)" ops "typed name kept"

  begin "create group"
  go_groups
  step "$T_GROUPS" pick "[new]"
  step "$T_ADDGRP" type ops
  step " Create group ops? " $B
  step "$T_ADDGRP" cancel; input=$STEP
  leave_groups
  finish
  assert_eq "$(dlg $input init)" ops "typed name kept"

  for row in "Keep home" "Delete home"; do
    begin "delete user, $row"
    user Delete
    step "$DELETE" pick "$row"
    step " Delete user alice? " $B
    step "$DELETE" cancel
    close_user alice
    finish
  done

  begin "delete group"
  group Delete
  step " Delete group devs? " $B
  step "$G" cancel
  leave_groups
  finish
done
pass
