#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-25: Exit (status 1) and Esc (status 255) go back one level without writing
put_keys "$ED1 a"
state() { snap "$SSHDIR"; stat -c '%n %y' "$SSHDIR" "$AK"; }
before=$(state)
for CASE in cancel esc; do
  new_run
  open_keys
  step "$T_KEYS" pick "[new]"
  step "$T_ADD" "$CASE"
  step "$T_KEYS" pick 1            # add box returned to the key list
  step "$(t_keymenu 1)" "$CASE"
  step "$T_KEYS" pick 1            # key menu returned to the key list
  step "$(t_keymenu 1)" pick Edit
  step "$(t_edit 1)" "$CASE"
  step "$T_KEYS" "$CASE"           # edit box returned to the key list
  close_all                        # key list returned to the property menu
  run_luser
  assert_eq "$(state)" "$before" "file unchanged"
done

pass
