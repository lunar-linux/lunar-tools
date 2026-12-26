#!/bin/bash
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/helpers-long.sh"

# AC-32: the input box exits 139; a --form box takes over
CHECK="This is a long line. Check it and select OK again."
AGAIN="This is a long line. Please paste it again."
first=$(long_line "$ED1 first-" 3000)
confirmed=$(long_line "$ED1 confirmed-" 3100)

start() {
  CASE=$1
  reset_ssh
  new_run
  open_keys
  step "$T_KEYS" pick "[new]"
}
assert_second() { # assert_second STEP TEXT INITIAL
  assert_form "$1"
  assert_msg "$1" "$2"
  assert_init "$1" "$3"
}

start "text returned"
crash_step "$T_ADD" "$first"
step "$T_ADD" typed "$confirmed"; second=$STEP
close_keys
run_luser
assert_second "$second" "$CHECK" "$first"
assert_lines "$AK" "$confirmed"

start "nothing returned"
crash_step "$T_ADD"
step "$T_ADD" typed "$confirmed"; second=$STEP
close_keys
run_luser
assert_second "$second" "$AGAIN" ""
assert_lines "$AK" "$confirmed"

bad=$(long_line "garbage " 3000)
for returned in "$bad" ""; do
  start "refused text, first box returned ${#returned} characters"
  crash_step "$T_ADD" "$returned"
  step "$T_ADD" typed "$bad"
  step "$T_ERR" msg; err=$STEP
  step "$T_ADD" typed "$confirmed"; reopened=$STEP
  close_keys
  run_luser
  assert_msg "$err" "Not a valid SSH public key."
  assert_form "$reopened"
  assert_init "$reopened" "$bad"
  assert_lines "$AK" "$confirmed"
done

# the rest of the first paste, with a second line, is still arriving
for returned in "" "$first"; do
  start "paste still arriving, first box returned ${#returned} characters"
  crash_paste_step "$T_ADD" "$first"$'\r'"$ED2 stray"$'\r' "$returned"
  step "$T_ADD" typed "$confirmed"; second=$STEP
  close_keys
  run_luser_slow_pty # also fails if pasted input reaches a later dialog
  if [ -n "$returned" ]; then
    assert_second "$second" "$CHECK" "$returned"
  else
    assert_second "$second" "$AGAIN" ""
  fi
  assert_lines "$AK" "$confirmed"
done

# a too long line is refused in the --form box, which reopens holding it
toolong=$(long_line "$ED1 toolong-" 16384)
start "too long in the --form box"
crash_step "$T_ADD"
step "$T_ADD" typed "$toolong"; second=$STEP
step "$T_ERR" msg "" "test ! -s $AK"; err=$STEP
step "$T_ADD" typed "$confirmed"; reopened=$STEP
close_keys
run_luser
assert_form "$second"
assert_msg "$err" "This line is too long (16383 characters at most)."
assert_form "$reopened"
assert_init "$reopened" "$toolong"
assert_lines "$AK" "$confirmed"

CASE="edit of a 2000 character line"
limit=$(long_line "$ED1 old-" 2000)
assert_eq "${#limit}" 2000 "test fixture: line length"
reset_ssh
put_keys "$limit"
new_run
open_keys
key_action 1 Edit
step "$(t_edit 1)" typed "$ED1 new"; box=$STEP
close_keys
run_luser
assert_eq "$(dlg "$box" type)" inputbox "widget of the edit box"
[ ! -f "$DLG/log/$box/widget" ] || fail "a 2000 character line opened a --form box"
assert_init "$box" "$limit"
assert_lines "$AK" "$ED1 new"

CASE="edit of a 2001 character line"
long=$(long_line "$ED1 old-" 2001)
reset_ssh
put_keys "$long"
new_run
open_keys
key_action 1 Edit
step "$(t_edit 1)" typed "$ED1 new"; box=$STEP
close_keys
run_luser
assert_form "$box"
assert_init "$box" "$long"
assert_lines "$AK" "$ED1 new"

pass
