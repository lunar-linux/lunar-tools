#!/bin/bash
# AC-2: Main menu and going back
. "$(dirname "$0")/helpers.sh"
usermod -c "Alice Smith" alice
set_password alice Old-pass1
groupadd -g 1004 devs
usermod -aG devs alice
save_state
before=$(snapshot)

main() { step "$T_MAIN" pick "$1"; [ -n "${m-}" ] || m=$STEP; }

# Every screen is entered and left again with $1 (cancel or esc).
walk() {
  local B=$1 u g
  u=$(t_user alice)
  g=$(t_group devs)
  m=
  main Users;  step "$T_USERS" "$B"
  main Users;  step "$T_USERS" pick "[system]"; step "$T_USERS" "$B"
  main Users
  step "$T_USERS" pick "[new]";      step "$T_ADD" "$B"
  step "$T_USERS" pick "[system]"
  step "$T_USERS" pick "[new system]"; step "$T_ADDSYS" "$B"
  step "$T_USERS" pick alice
  step "$u" pick Details;         step " Details for alice " "$B"
  step "$u" pick Password;        step " Password for alice " "$B"
  step "$u" pick Shell;           step " Shell for alice " "$B"
  step "$u" pick Shell;           step " Shell for alice " pick "[custom]"
  step " Custom shell for alice " "$B"; step " Shell for alice " "$B"
  step "$u" pick Groups;          step " Groups for alice " "$B"
  step "$u" pick "Primary group"; step " Primary group for alice " "$B"
  step "$u" pick "SSH keys";      step " SSH keys for alice " "$B"
  step "$u" pick Login;           step " Disable login for alice? " "$B"
  step "$u" pick "Other info";    step " Other info for alice " "$B"
  step "$u" pick Delete;          step " Delete alice " "$B"
  step "$u" "$B"
  step "$T_USERS" "$B"
  main Groups; step "$T_GROUPS" "$B"
  main Groups
  step "$T_GROUPS" pick "[new]"; step "$T_ADDGRP" "$B"
  step "$T_GROUPS" pick devs
  step "$g" pick Members;        step " Members of devs " "$B"
  step "$g" pick Rename;         step " Rename group devs " "$B"
  step "$g" pick Delete;         step " Delete group devs? " "$B"
  step "$g" "$B"
  step "$T_GROUPS" "$B"
}

for B in cancel esc; do
  CASE="back with $B, leave with cancel"
  new_run
  walk "$B"
  step "$T_MAIN" cancel
  run_luser
  assert_menu "$m" "$T_MAIN" Users Groups
  assert_eq "$(snapshot)" "$before" "nothing may change"
done

CASE="esc at the main menu"
new_run
step "$T_MAIN" esc
run_luser
assert_menu 1 "$T_MAIN" Users Groups

CASE="exit at the main menu"
new_run
step "$T_MAIN" cancel
run_luser
assert_menu 1 "$T_MAIN" Users Groups
assert_eq "$(snapshot)" "$before" "nothing may change"
pass
