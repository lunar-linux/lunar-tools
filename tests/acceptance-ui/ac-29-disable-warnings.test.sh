#!/bin/bash
# AC-29: Warnings when disabling
. "$(dirname "$0")/helpers.sh"
set_password alice Old-pass1
save_state
T=" alice (UID 1000, group alice) "
DIS=" Disable login for alice? "
DEL=" Delete user alice? "
RUNNING="Programs that are already running are not stopped."
AS="You are logged in as alice."

# logname_is NAME: what logname reports; empty NAME makes it fail
logname_is() {
  if [ -n "$1" ]; then
    printf '#!/bin/sh\necho %s\n' "$1" > "$DLG/stubs/logname"
  else
    printf '#!/bin/sh\necho "logname: no login name" >&2\nexit 1\n' > "$DLG/stubs/logname"
  fi
  chmod 755 "$DLG/stubs/logname"
}

# disable STATE: show the Disable summary and refuse it
disable() {
  restore_state; new_run
  case $1 in
    "only SSH keys") usermod -p '!' alice ;;
    "password locked") usermod -L alice ;;
  esac
  before=$(snapshot)
  open_user alice
  step "$T" pick Login
  [ "$1" != "password locked" ] || step " Login for alice " pick Disable
  step "$DIS" no; sum=$STEP
  opt " Login for alice " cancel
  close_user alice
  run_luser
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
  assert_text "$sum" "$RUNNING"
  assert_text "$sum" "This also blocks SSH keys."
}

# delete: show the Delete question and refuse it
delete() {
  restore_state; new_run
  before=$(snapshot)
  open_user alice
  step "$T" pick Delete
  step " Delete alice " pick "Keep home"
  step "$DEL" no; q=$STEP
  step " Delete alice " cancel
  close_user alice
  run_luser
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
  assert_eq "$(dlg "$q" defaultno)" yes "No preselected"
}

logname_is alice
for state in enabled "only SSH keys" "password locked"; do
  CASE="disable ($state), logname alice"
  disable "$state"
  assert_text "$sum" "$AS"
  assert_eq "$(dlg "$sum" defaultno)" yes "No preselected"
done
CASE="delete, logname alice"
delete
assert_text "$q" "$AS"

logname_is bob
CASE="disable, logname bob"
disable enabled
assert_no_text "$sum" "You are logged in as"
CASE="delete, logname bob"
delete
assert_no_text "$q" "You are logged in as"

logname_is ""
CASE="disable, logname fails"
disable enabled
assert_no_text "$sum" "You are logged in as"
CASE="delete, logname fails"
delete
assert_no_text "$q" "You are logged in as"

# SUDO_USER, when set, wins over logname
logname_is alice
export SUDO_USER=bob
CASE="disable, SUDO_USER bob, logname alice"
disable enabled
assert_no_text "$sum" "You are logged in as"
CASE="delete, SUDO_USER bob, logname alice"
delete
assert_no_text "$q" "You are logged in as"
pass
