#!/bin/bash
# AC-16: Disable and enable a login
. "$(dirname "$0")/helpers.sh"
set_password alice Old-pass1
H=$(sh_ alice 2)
save_state
T=" alice (UID 1000, group alice) "
DIS=" Disable login for alice? "
ENA=" Enable login for alice? "
MENU=" Login for alice "

begin() { restore_state; new_run; }
login() { step "$T" pick Login; }
end() { step "$T" cancel; screen=$STEP; leave_users; run_luser; }

CASE="disable"
begin
open_user alice; login
step "$DIS" yes; sum=$STEP
end
assert_line $sum 'usermod -L -e 1 alice'
assert_text $sum "This also blocks SSH keys."
assert_no_text $sum "You are logged in as"
assert_cmds 'usermod -L -e 1 alice'
assert_eq "$(sh_ alice 2)" "!$H" "password locked"
assert_eq "$(sh_ alice 8)" 1 "expiry"
assert_row $screen Login disabled
assert_cursor $screen Login

CASE="enable a disabled account"
new_run
open_user alice; login
step "$ENA" yes; sum=$STEP
end
assert_line $sum "usermod -U -e '' alice"
assert_cmds "usermod -U -e '' alice"
assert_eq "$(sh_ alice 2)" "$H" "old password works again"
assert_password alice Old-pass1
assert_eq "$(sh_ alice 8)" "" "no expiry date"
assert_row $screen Login enabled

CASE="summary refused"
begin
before=$(snapshot)
open_user alice; login
step "$DIS" no
end
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing changes"

for f in '!' '*'; do
  CASE="only SSH keys ($f)"
  begin
  usermod -p "$f" alice
  open_user alice; login
  step "$DIS" yes
  step "$T" pick Login; disabled=$STEP
  step "$ENA" yes; sum=$STEP
  end
  assert_row $disabled Login disabled
  assert_row $disabled Password none
  assert_line $sum "usermod -e '' alice"
  assert_cmds 'usermod -L -e 1 alice' "usermod -e '' alice"
  assert_eq "$(sh_ alice 8)" "" "no expiry date"
  assert_row $screen Login "only SSH keys"
  assert_row $screen Password none
done

CASE="empty password is not restored"
begin
usermod -p '' alice
open_user alice; login
step "$DIS" yes
login
step "$ENA" yes
end
[ -n "$(sh_ alice 2)" ] || fail "alice has an empty password again"
assert_eq "$(sh_ alice 8)" "" "no expiry date"
assert_row $screen Password none

CASE="password locked, enable"
begin
usermod -L alice
open_user alice; login
step "$MENU" pick Enable; menu=$STEP
step "$ENA" yes
end
assert_menu $menu "$MENU" Enable Disable
assert_cmds "usermod -U -e '' alice"
assert_eq "$(sh_ alice 2)" "$H" "password unlocked"
assert_row $screen Login enabled

CASE="password locked, disable"
begin
usermod -L alice
open_user alice; login
step "$MENU" pick Disable
step "$DIS" yes; sum=$STEP
end
assert_text $sum "This also blocks SSH keys."
assert_cmds 'usermod -L -e 1 alice'
assert_eq "$(sh_ alice 8)" 1 "expiry"
assert_row $screen Login disabled

for B in cancel esc; do
  CASE="password locked, $B in the menu"
  begin
  usermod -L alice
  before=$(snapshot)
  open_user alice; login
  step "$MENU" "$B"
  end
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
done

CASE="disabled with a locked password enables directly"
begin
usermod -L -e 1 alice
open_user alice; login
step "$ENA" yes
end
assert_cmds "usermod -U -e '' alice"

CASE="root"
begin
before=$(snapshot)
R=" root (UID 0, group root) "
open_user root
step "$R" pick Login
step "$T_ERR" ok; err=$STEP
step "$R" cancel
leave_users
run_luser
assert_error $err "root can't be disabled."
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing changes"

CASE="SUDO_USER is alice"
begin
export SUDO_USER=alice
open_user alice; login
step "$DIS" no; sum=$STEP
end
assert_text $sum "You are logged in as alice."
assert_text $sum "This also blocks SSH keys."
assert_eq "$(dlg $sum defaultno)" yes "No preselected"
assert_no_cmds

CASE="SUDO_USER is someone else"
begin
export SUDO_USER=bob
open_user alice; login
step "$DIS" no; sum=$STEP
end
assert_no_text $sum "You are logged in as"
pass
