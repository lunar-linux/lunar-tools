#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-33: extra pasted lines are dropped without a message (real dialog on a pty).
# No message box is scripted for them, so showing one fails the run.
for nl in $'\r' $'\n'; do
  CASE="edit box, newline $(printf '%q' "$nl")"
  put_keys "$ED1 a"
  new_run
  open_keys
  key_action 1 Edit
  # the box holds "ED1 a"; the paste is appended to it
  step "$(t_edit 1)" paste "-more$nl$ED2 b$nl"
  close_keys
  run_luser_pty # also fails if pasted input is still queued when a later dialog opens
  assert_lines "$AK" "$ED1 a-more"

  CASE="refused add, newline $(printf '%q' "$nl")"
  reset_ssh
  new_run
  open_keys
  step "$T_KEYS" pick "[new]"
  step "$T_ADD" paste "garbage$nl$ED2 b$nl"
  step "$T_ERR" msg; err=$STEP
  step "$T_ADD" typed "$ED1 a"; reopened=$STEP
  close_keys
  run_luser_pty
  assert_msg "$err" "Not a valid SSH public key."
  assert_init "$reopened" "garbage"
  assert_lines "$AK" "$ED1 a"
done

pass
