#!/bin/bash
# AC-8: Going back while adding, and an existing home
. "$(dirname "$0")/helpers.sh"
save_state
FIELDS=(Username=carol "Full name=Carol White" Shell=/bin/bash Password=Sekret-1 "Repeat password=Sekret-1")

for B in cancel esc; do
  CASE="back with $B"
  restore_state; new_run
  before=$(snapshot)
  go_users
  step "$T_USERS" pick "[new]"
  fill "$T_ADD" "${FIELDS[@]}" "Home directory=/srv/carol"
  step " Groups for carol " check "+audio +users"
  step " Create user carol? " "$B"
  step " Groups for carol " "$B"; groups=$STEP
  step "$T_ADD" cancel; form=$STEP
  leave_users
  run_luser
  assert_eq "$(ticked $groups)" "audio users " "ticks kept"
  assert_field $form Username carol
  assert_field $form "Full name" "Carol White"
  assert_field $form "Home directory" /srv/carol
  assert_field $form Shell /bin/bash
  assert_field $form Password ""
  assert_field $form "Repeat password" ""
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing may be created"
done

# existing CASE HOMEFIELD PATH
existing() {
  CASE=$1
  restore_state; new_run
  mkdir -p "$3"
  echo keep > "$3/file"
  chmod 0750 "$3"
  local before
  before=$(find "$3" -printf '%p %y %m %u:%g %s\n' | sort)
  go_users
  step "$T_USERS" pick "[new]"
  fill "$T_ADD" "${FIELDS[@]}" "Home directory=$2"
  step " Groups for carol " ok
  step " Create user carol? " yes; summary=$STEP
  step " carol (UID 1002, group carol) " cancel
  leave_users
  run_luser
  assert_text $summary "$3 already exists. Its files and owner will not change."
  assert_eq "$(pw carol 6)" "$3" "home"
  assert_eq "$(find "$3" -printf '%p %y %m %u:%g %s\n' | sort)" "$before" "files and owner unchanged"
}
existing "default home exists" "" /home/carol
existing "given home exists" /srv/old /srv/old

CASE="home does not exist"
restore_state; new_run
go_users
step "$T_USERS" pick "[new]"
fill "$T_ADD" "${FIELDS[@]}" "Home directory="
step " Groups for carol " ok
step " Create user carol? " cancel; summary=$STEP
step " Groups for carol " cancel
step "$T_ADD" cancel
leave_users
run_luser
assert_no_text $summary "already exists"
pass
