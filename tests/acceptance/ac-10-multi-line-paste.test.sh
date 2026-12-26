#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-10: only the first line of a multi-line paste is used (real dialog input box on a pty)
for nl in $'\r' $'\n'; do
  CASE="two lines, newline $(printf '%q' "$nl")"
  reset_ssh
  new_run
  open_keys
  step "$T_KEYS" pick "[new]"
  step "$T_ADD" paste "$ED1 a$nl$ED2 b$nl"
  step '*any' msg; msg=$STEP
  close_keys
  run_luser_pty # also fails if pasted input is still queued when a later dialog opens
  assert_msg "$msg" "Only the first line was added. Add each further key separately."
  assert_lines "$AK" "$ED1 a"

  for tail in "$nl" "$nl$nl$nl"; do
    CASE="one line followed by $(printf '%q' "$tail")"
    reset_ssh
    new_run
    open_keys
    step "$T_KEYS" pick "[new]"
    step "$T_ADD" paste "$ED1 a$tail"
    close_keys
    run_luser_pty # a message box would be an unscripted dialog
    assert_lines "$AK" "$ED1 a"
  done
done

pass
