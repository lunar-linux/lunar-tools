#!/bin/bash
# AC-20: Delete a user
. "$(dirname "$0")/helpers.sh"
echo data > /home/alice/keep.txt
chown alice:alice /home/alice/keep.txt
echo mail > /var/mail/alice
chown alice:mail /var/mail/alice
echo elsewhere > /srv/alice-file
chown alice:alice /srv/alice-file
save_state
T=" alice (UID 1000, group alice) "
M=" Delete alice "
Q=" Delete user alice? "

begin() { restore_state; new_run; }

# delete ROW: choose it and answer Yes; the user list follows
delete() {
  open_user alice
  step "$T" pick Delete
  step "$M" pick "$1"; menu=$STEP
  step "$Q" yes; q=$STEP
  step "$T_USERS" cancel; list=$STEP
  step "$T_MAIN" cancel
  run_luser
  assert_summarised
  assert_eq "$(dlg $q defaultno)" yes "No preselected"
  assert_no_user alice
  assert_eq "$(tags $list)" "$(printf '%s\n' '[new]' bob root '[system]')" "user list after deleting"
  assert_eq "$(cat /srv/alice-file)" elsewhere "files elsewhere stay"
}

CASE="keep home"
begin
delete "Keep home"
assert_menu $menu "$M" "Keep home" "Delete home"
assert_row $menu "Keep home" "Keep /home/alice"
assert_row $menu "Delete home" "Delete /home/alice and the mailbox"
assert_text $menu "Other files owned by alice are kept."
assert_no_text $q "You are logged in as"
assert_cmds "userdel alice"
assert_eq "$(cat /home/alice/keep.txt)" data "home stays"

CASE="delete home"
begin
delete "Delete home"
assert_eq "$(cmds | grep '^userdel')" "userdel -r alice" "userdel call"
[ ! -e /home/alice ] || fail "/home/alice still exists"
[ ! -e /var/mail/alice ] || fail "mailbox still exists"

CASE="answer No"
begin
export SUDO_USER=alice
before=$(snapshot)
open_user alice
step "$T" pick Delete
step "$M" pick "Delete home"
step "$Q" no; q=$STEP
step "$M" cancel
close_user alice
run_luser
unset SUDO_USER
assert_text $q "You are logged in as alice."
assert_eq "$(dlg $q defaultno)" yes "No preselected"
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing changes"

# no_delete_home: only Keep home is offered
no_delete_home() {
  open_user alice
  step "$T" pick Delete
  step "$M" cancel; menu=$STEP
  close_user alice
  run_luser
  assert_menu $menu "$M" "Keep home"
}
CASE="home missing"
begin
rm -rf /home/alice
no_delete_home
CASE="home owned by someone else"
begin
chown root:root /home/alice
no_delete_home

CASE="root"
begin
before=$(snapshot)
R=" root (UID 0, group root) "
open_user root
step "$R" pick Delete
step "$T_ERR" ok; err=$STEP
step "$R" cancel
leave_users
run_luser
assert_error $err "root can't be deleted."
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing changes"
pass
