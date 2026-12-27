#!/bin/bash
# AC-42: Sudo on the user screen
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/helpers-sudo.sh"
set_password alice Old-pass1
save_state
T=" alice (UID 1000, group alice) "

for A in yes no; do
  CASE="allow: $A"
  begin
  open_user alice
  step "$T" pick Sudo
  step " Allow sudo for alice? " $A; summary=$STEP
  step "$T" cancel; after=$STEP
  leave_users
  run_luser
  assert_eq "$(dlg $summary norm)" "Allow sudo with $D/luser-alice" "summary"
  assert_cursor $after Sudo
  if [ $A = yes ]; then
    assert_row $after Sudo "yes, with password"
    assert_rule alice
  else
    assert_row $after Sudo no
    assert_no_rule alice
  fi
done

for A in yes no; do
  CASE="remove: $A"
  begin
  rule_of alice > $D/luser-alice
  chmod 440 $D/luser-alice
  export SUDO_USER=alice
  open_user alice
  step "$T" pick Sudo
  step " Remove sudo from alice? " $A; summary=$STEP
  step "$T" cancel; after=$STEP
  leave_users
  run_luser
  unset SUDO_USER
  assert_line $summary "Remove the sudo rule $D/luser-alice"
  assert_line $summary "You are logged in as alice."
  assert_eq "$(dlg $summary defaultno)" yes "No is preselected"
  if [ $A = yes ]; then assert_row $after Sudo no; assert_no_rule alice
  else assert_row $after Sudo "yes, with password"; assert_rule alice; fi
done

for state in none locked; do
  CASE="no password to use with sudo: $state"
  begin
  if [ $state = none ]; then usermod -p '!' alice; else usermod -L alice; fi
  open_user alice
  step "$T" pick Sudo
  step " Allow sudo for alice? " no; summary=$STEP
  step "$T" cancel
  leave_users
  run_luser
  assert_line $summary "Sudo won't work until the user has a password."
done

rules() { ls -A $D; cat $D/* 2>/dev/null || :; }
# other CASE: a rule that luser didn't write
other() {
  CASE=$1
  local before
  before=$(rules)
  open_user alice
  step "$T" pick Sudo; row=$STEP
  step "$T_ERR" ok; err=$STEP
  step "$T" cancel
  leave_users
  run_luser
  assert_row $row Sudo "yes, by another rule"
  assert_error $err "alice can use sudo by a rule that luser didn't add. Look in /etc/sudoers and /etc/sudoers.d, and at the groups of alice."
  assert_eq "$(rules)" "$before" "rules unchanged"
}
begin; usermod -aG sudo alice
other "by a group"
begin; echo 'alice ALL=(ALL) NOPASSWD:ALL' > $D/90-cloud-init-users
other "cloud-init"
begin; echo 'alice ALL=(ALL:ALL) NOPASSWD: ALL' > $D/luser-alice
other "own file changed by hand"

CASE="a rule for one command is not full access"
begin
echo 'alice ALL=(root) /usr/bin/id' > $D/some-command
open_user alice
step "$T" pick Sudo; row=$STEP
step " Allow sudo for alice? " yes
step "$T" cancel; after=$STEP
leave_users
run_luser
assert_row $row Sudo no
assert_row $after Sudo "yes, with password"
assert_rule alice

CASE="other rules in the file of luser"
begin
echo 'alice ALL=(root) /usr/bin/id' > $D/luser-alice
open_user alice
step "$T" pick Sudo
step " Allow sudo for alice? " yes
step "$T_ERR" ok; err=$STEP
step "$T" cancel
leave_users
run_luser
assert_text $err "$D/luser-alice already exists with other rules."
assert_eq "$(cat $D/luser-alice)" 'alice ALL=(root) /usr/bin/id' "file unchanged"

CASE="root"
begin
R=" root (UID 0, group root) "
open_user root
step "$R" pick Sudo; row=$STEP
step "$T_ERR" ok; err=$STEP
step "$R" cancel
leave_users
run_luser
assert_row $row Sudo "not needed"
assert_error $err "root doesn't need sudo."

CASE="a name that does not fit in a sudo rule"
begin
useradd --badname -M -U Al.x
B="$(t_user Al.x)"
open_user Al.x
step "$B" pick Sudo
step "$T_ERR" ok; err=$STEP
step "$B" cancel
leave_users
run_luser
assert_error $err "luser can't write a sudo rule for a user with this name."
assert_eq "$(ls -A $D)" "" "no file written"
pass
