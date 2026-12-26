#!/bin/bash
# AC-26: Typed text is never run
. "$(dirname "$0")/helpers.sh"
save_state
T=" alice (UID 1000, group alice) "
V='q"u '\''s $(touch /tmp/ran) ; back\slash `touch /tmp/ran` end'
P='p"w'\''d $(touch /tmp/ran);\x'
BAD_NAME="Not a valid username. Use at most 32 lowercase letters, digits, - and _, starting with a letter or _."
BAD_GROUP="Not a valid group name. Use at most 32 lowercase letters, digits, - and _, starting with a letter or _."
INPUTS=('a"b' "a'b" '$(touch /tmp/ran)' 'a;touch /tmp/ran' 'a\b')

begin() { restore_state; new_run; }
notrun() { [ ! -e /tmp/ran ] || fail "/tmp/ran exists: typed text was run"; }

for x in "${INPUTS[@]}"; do
  CASE="add user, username '$x'"
  begin
  go_users
  step "$T_USERS" pick "[new]"
  fill "$T_ADD" "Username=$x"
  step "$T_ERR" ok; err=$STEP
  step "$T_ADD" cancel
  leave_users
  run_luser
  notrun
  assert_error $err "$BAD_NAME"
  assert_no_cmds

  CASE="add group, name '$x'"
  begin
  go_groups
  step "$T_GROUPS" pick "[new]"
  step "$T_ADDGRP" type "$x"
  step "$T_ERR" ok; err=$STEP
  step "$T_ADDGRP" cancel
  leave_groups
  run_luser
  notrun
  assert_error $err "$BAD_GROUP"
  assert_no_cmds

  CASE="rename group to '$x'"
  begin
  groupadd -g 1004 devs
  go_groups
  step "$T_GROUPS" pick devs
  step " devs (GID 1004) " pick Rename
  step " Rename group devs " type "$x"
  step "$T_ERR" ok; err=$STEP
  step " Rename group devs " cancel
  step " devs (GID 1004) " cancel
  leave_groups
  run_luser
  notrun
  assert_error $err "$BAD_GROUP"
  assert_no_cmds

  CASE="rename user to '$x'"
  begin
  open_user alice
  step "$T" pick Details
  fill " Details for alice " "Username=$x"
  step "$T_ERR" ok; err=$STEP
  step " Details for alice " cancel
  close_user alice
  run_luser
  notrun
  assert_error $err "$BAD_NAME"
  assert_no_cmds

  CASE="shell '$x'"
  begin
  go_users
  step "$T_USERS" pick "[new]"
  fill "$T_ADD" Username=carol "Shell=$x"
  step "$T_ERR" ok; err=$STEP
  step "$T_ADD" cancel
  step "$T_USERS" pick alice
  step "$T" pick Shell
  step " Shell for alice " pick "[custom]"
  step " Custom shell for alice " type "$x"
  step "$T_ERR" ok; err2=$STEP
  opt " Custom shell for alice " cancel
  opt " Shell for alice " cancel
  close_user alice
  run_luser
  notrun
  assert_error $err "The shell $x is not valid."
  assert_error $err2 "The shell $x is not valid."
  assert_no_cmds
done

# system_form Field=value...: from the system user form
system_form() {
  go_users
  step "$T_USERS" pick "[system]"
  step "$T_USERS" pick "[new system]"
  fill "$T_ADDSYS" "$@"
}
refused_system() { # refused_system MESSAGE Field=value...
  local msg=$1 before
  shift
  begin
  before=$(snapshot)
  system_form "$@"
  step "$T_ERR" ok; err=$STEP
  opt "$T_ADDSYS" cancel
  leave_users
  run_luser
  notrun
  assert_error $err "$msg"
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
}
for x in "${INPUTS[@]}"; do
  CASE="system user, username '$x'"
  refused_system "$BAD_NAME" "Username=$x"
  CASE="system user, shell '$x'"
  refused_system "The shell $x is not valid." Username=svc1 "Shell=$x"
done

CASE="system user: full name and home"
begin
HOME_TYPED='/srv/s"o'\''m $(touch /tmp/ran);\e'
system_form Username=svc1 "Full name=$V" "Home directory=$HOME_TYPED"
opt " Groups for svc1 " ok
step "*" yes
opt "re: svc1 \\(UID [0-9]+, group svc1\\) " cancel
leave_users
run_luser
notrun
assert_summarised
assert_eq "$(pw svc1 5 | cut -d, -f1)" "$V" "full name stored as typed"
assert_eq "$(pw svc1 6)" "$HOME_TYPED" "home stored as typed"
[ -d "$HOME_TYPED" ] || fail "home not created under the typed name"

CASE="SSH key comment"
begin
chmod 0755 /home/alice
ssh-keygen -q -t ed25519 -N '' -C x -f /tmp/key26
KEY="$(cut -d' ' -f1,2 /tmp/key26.pub) "'"x" $(touch /tmp/ran) ; '\''y'\'
open_user alice
step "$T" pick "SSH keys"
step " SSH keys for alice " pick "[new]"
step " Add an SSH key for alice " type "$KEY"
step " SSH keys for alice " cancel
close_user alice
run_luser
notrun
printf '%s\n' "$KEY" | cmp -s - /home/alice/.ssh/authorized_keys \
  || fail "key not stored as typed: $(cat /home/alice/.ssh/authorized_keys 2>&1)"

CASE="add form: full name, home, password"
begin
HOME_TYPED='/srv/h"o'\''m $(touch /tmp/ran);\e'
go_users
step "$T_USERS" pick "[new]"
fill "$T_ADD" Username=carol "Full name=$V" "Home directory=$HOME_TYPED" \
  "Password=$P" "Repeat password=$P"
step " Groups for carol " ok
step " Create user carol? " yes
step " carol (UID 1002, group carol) " cancel; screen=$STEP
leave_users
run_luser
notrun
assert_eq "$(pw carol 5 | cut -d, -f1)" "$V" "full name stored as typed"
assert_eq "$(pw carol 6)" "$HOME_TYPED" "home stored as typed"
[ -d "$HOME_TYPED" ] || fail "home not created under the typed name"
assert_password carol "$P"
assert_no_secret "$P"
assert_row $screen Details "$V, $HOME_TYPED"

CASE="details: full name and home"
begin
HOME_TYPED='/srv/d"'\''$(touch /tmp/ran);\t'
open_user alice
step "$T" pick Details
fill " Details for alice " "Full name=$V" "Home directory=$HOME_TYPED"
step " Move the files? " no
step " Change alice? " yes
step "$T" cancel
leave_users
run_luser
notrun
assert_eq "$(pw alice 5 | cut -d, -f1)" "$V" "full name stored as typed"
assert_eq "$(pw alice 6)" "$HOME_TYPED" "home stored as typed"

CASE="password form"
begin
open_user alice
step "$T" pick Password
fill " Password for alice " "New password=$P" "Repeat password=$P"
close_user alice
run_luser
notrun
assert_password alice "$P"
assert_no_secret "$P"

CASE="other info"
begin
open_user alice
step "$T" pick "Other info"
fill " Other info for alice " 'Room=r"1' "Work phone=w'2" 'Home phone=$(touch /tmp/ran)' 'Other=;o\x `touch /tmp/ran`'
step "*" yes
close_user alice
run_luser
notrun
assert_eq "$(pw alice 5 | awk -F, '{ print $2 }')" 'r"1' "room"
assert_eq "$(pw alice 5 | awk -F, '{ print $3 }')" "w'2" "work phone"
assert_eq "$(pw alice 5 | awk -F, '{ print $4 }')" '$(touch /tmp/ran)' "home phone"
assert_eq "$(pw alice 5 | awk -F, '{ print $5 }')" ';o\x `touch /tmp/ran`' "other"
pass
