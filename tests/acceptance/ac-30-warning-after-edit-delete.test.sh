#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-30: the home directory warning is also shown after edit and delete
warning="/home/alice is writable by group or others (0775). sshd will ignore these keys until this is fixed."
put_keys "$ED1 a" "$RSA1 b"
chmod 0775 "$AHOME"

open_keys
key_action 1 Edit
step "$(t_edit 1)" typed "$ED1 c"
step "$T_WARN" msg "" "cp $AK /tmp/after-edit"; edited=$STEP
key_action 2 Delete
step "$T_CONFIRM" yes
step "$T_WARN" msg; deleted=$STEP
close_keys
run_luser

assert_msg "$edited" "$warning"
assert_lines /tmp/after-edit "$ED1 c" "$RSA1 b"
assert_msg "$deleted" "$warning"
assert_lines "$AK" "$ED1 c"

pass
