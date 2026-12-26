#!/bin/bash
# AC-13: Renaming a user
. "$(dirname "$0")/helpers.sh"
save_state
T=" alice (UID 1000, group alice) "
BAD_NAME="Not a valid username. Use at most 32 lowercase letters, digits, - and _, starting with a letter or _."

# rename NEW GROUP-TITLE
rename() {
  new_run
  open_user alice
  step "$T" pick Details
  fill " Details for alice " "Username=$1"
  step " Change alice? " yes
  step " $1 (UID 1000, group $2) " cancel; screen=$STEP
  leave_users
  run_luser
  assert_summarised
  assert_no_user alice
  assert_eq "$(pw "$1" 3)" 1000 "UID"
  assert_eq "$(pw "$1" 6)" /home/alice "home stays"
  [ -d /home/alice ] || fail "/home/alice is gone"
  [ ! -e "/home/$1" ] || fail "/home/$1 must not exist"
  assert_eq "$(stat -c %u:%g /home/alice)" "1000:$(pw "$1" 4)" "owner of the home" 
}

CASE="with own group"
restore_state
rename alicia alicia
assert_no_group alice
assert_eq "$(gr alicia 3)" 1000 "GID"
assert_eq "$(pw alicia 4)" 1000 "primary group"

CASE="valid name _a-1"
restore_state
rename _a-1 _a-1
assert_eq "$(gr _a-1 3)" 1000 "GID"

CASE="valid name of 32 characters"
restore_state
N32=abcdefghijklmnopqrstuvwxyz012345
assert_eq "${#N32}" 32 "setup"
rename $N32 $N32
assert_eq "$(gr $N32 3)" 1000 "GID"

CASE="primary group users"
restore_state
usermod -g users alice
chown -R alice:users /home/alice
T=" alice (UID 1000, group users) "
rename alicia users
T=" alice (UID 1000, group alice) "
assert_eq "$(gr alice 3)" 1000 "group alice is left alone"
assert_no_group alicia
assert_eq "$(pw alicia 4)" 100 "primary group"

# refused NEW MESSAGE
refused() {
  CASE="new name '$1'"
  restore_state; new_run
  local before
  before=$(snapshot)
  open_user alice
  step "$T" pick Details
  fill " Details for alice " "Username=$1"
  step "$T_ERR" ok; err=$STEP
  step " Details for alice " cancel; again=$STEP
  close_user alice
  run_luser
  assert_error $err "$2"
  assert_field $again Username "$1"
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
}
for n in Bad 1abc "a b" -x abcdefghijklmnopqrstuvwxyz0123456; do
  refused "$n" "$BAD_NAME"
done
refused bob "User bob already exists."
refused audio "A group named audio already exists."

CASE="root"
restore_state; new_run
before=$(snapshot)
R=" root (UID 0, group root) "
open_user root
step "$R" pick Details
fill " Details for root " Username=admin
step "$T_ERR" ok; err=$STEP
opt " Details for root " cancel
step "$R" cancel
leave_users
run_luser
assert_error $err "root can't be renamed."
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing changes"
pass
