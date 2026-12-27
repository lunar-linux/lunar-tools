#!/bin/bash
# AC-8: Going back while adding, and an existing home
. "$(dirname "$0")/helpers.sh"
save_state
FIELDS=(Username=carol "Full name=Carol White" Shell=/bin/sh Password=Sekret-1 "Repeat password=Sekret-1")

for B in cancel esc; do
  CASE="back with $B"
  restore_state; new_run
  before=$(snapshot)
  go_users
  step "$T_USERS" add
  fill "$T_ADD" "${FIELDS[@]}"
  new_groups carol "+audio +users"
  step " New user carol " pick "Home directory"
  step " New user carol " pick "Default group"
  step " New user carol " pick Sudo
  step " New user carol " create
  step " Create user carol? " "$B"
  step " New user carol " pick "Additional groups"; settings=$STEP
  step " Groups for carol " "$B"; groups=$STEP
  step " New user carol " "$B"
  step "$T_ADD" cancel; form=$STEP
  leave_users
  run_luser
  assert_eq "$(ticked $groups)" "audio " "ticks kept, without the primary group"
  assert_row $settings "Home directory" "don't create"
  assert_row $settings "Default group" "don't create, use users"
  assert_row $settings "Additional groups" audio
  assert_row $settings Sudo "yes, with password"
  assert_cursor $settings Sudo
  assert_field $form Username carol
  assert_field $form "Full name" "Carol White"
  assert_field $form Shell /bin/sh
  assert_field $form Password ""
  assert_field $form "Repeat password" ""
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing may be created"
done

# existing CASE PATH
existing() {
  CASE=$1
  restore_state; new_run
  mkdir -p "$2"
  echo keep > "$2/file"
  chmod 0750 "$2"
  local before
  before=$(find "$2" -printf '%p %y %m %u:%g %s\n' | sort)
  go_users
  step "$T_USERS" add
  fill "$T_ADD" "${FIELDS[@]}"
  step " New user carol " pick "Home directory"; settings=$STEP
  step "$T_ERR" ok; err=$STEP
  step " New user carol " create
  step " Create user carol? " yes; summary=$STEP
  step " carol (UID 1002, group carol) " cancel
  leave_users
  run_luser
  assert_row $settings "Home directory" "use $2, it already exists"
  assert_error $err "$2 already exists. Its files and owner will not change."
  assert_text $summary "$2 already exists. Its files and owner will not change."
  assert_eq "$(pw carol 6)" "$2" "home"
  assert_eq "$(find "$2" -printf '%p %y %m %u:%g %s\n' | sort)" "$before" "files and owner unchanged"
}
existing "default home exists" /home/carol

CASE="home does not exist"
restore_state; new_run
go_users
step "$T_USERS" add
fill "$T_ADD" "${FIELDS[@]}"
step " New user carol " create
step " Create user carol? " cancel; summary=$STEP
step " New user carol " cancel
step "$T_ADD" cancel
leave_users
run_luser
assert_no_text $summary "already exists"
pass
