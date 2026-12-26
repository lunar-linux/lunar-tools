#!/bin/bash
# AC-31: Account without a shadow entry
. "$(dirname "$0")/helpers.sh"
set_password alice Old-pass1
H=$(sh_ alice 2)
save_state
T=" alice (UID 1000, group alice) "

# check PASSWD-FIELD PASSWORD LOGIN
check() {
  CASE="passwd field '$1'"
  restore_state; new_run
  sed -i '/^alice:/d' /etc/shadow
  sed -i "s|^alice:[^:]*:|alice:$1:|" /etc/passwd
  assert_eq "$(grep -c '^alice:' /etc/shadow || true)" 0 "fixture: no shadow line"
  assert_eq "$(pw alice 2)" "$1" "fixture: passwd field"
  before=$(snapshot)
  open_user alice
  step "$T" cancel; screen=$STEP
  leave_users
  run_luser
  assert_row "$screen" Password "$2"
  assert_row "$screen" Login "$3"
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
}

check x none "only SSH keys"
check "" empty enabled
# the other rows of the AC-15 table
check "$H" set enabled
check "!$H" locked "password locked, SSH keys work"
for f in '!' '*' '!!' '!*' '!x'; do
  check "$f" none "only SSH keys"
done
pass
