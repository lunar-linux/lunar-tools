#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-23: the file changed while a dialog was open
printf '%s\n' "$RSA1 b" > /tmp/keys/other

CASE="edit"
put_keys "$ED1 a" "$RSA1 b"
open_keys
key_action 1 Edit
step "$(t_edit 1)" typed "$ED2 new" "sed -i 1d $AK"
step '*any' msg; msg=$STEP
step "$T_KEYS" cancel; list=$STEP
close_all
run_luser
assert_msg "$msg" "The file has changed, please try again."
assert_lines "$AK" "$RSA1 b"
assert_keylist "$list" "ssh-rsa  b"

CASE="delete"
put_keys "$ED1 a" "$RSA1 b"
new_run
open_keys
key_action 1 Delete
step "$T_CONFIRM" yes "" "cat /tmp/keys/other > $AK"
step '*any' msg; msg=$STEP
step "$T_KEYS" cancel; list=$STEP
close_all
run_luser
assert_msg "$msg" "The file has changed, please try again."
assert_lines "$AK" "$RSA1 b"
assert_keylist "$list" "ssh-rsa  b"

CASE="add"
put_keys "$ED1 a"
new_run
open_keys
step "$T_KEYS" pick "[new]"
step "$T_ADD" typed "$ED2 c" "cat /tmp/keys/other >> $AK"
close_keys
run_luser
assert_lines "$AK" "$ED1 a" "$RSA1 b" "$ED2 c"

pass
