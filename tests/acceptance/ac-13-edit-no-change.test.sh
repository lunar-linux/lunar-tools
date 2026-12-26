#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-13: edit without a change writes nothing
put_keys "$ED1 a"
chmod 0644 "$AK"
chmod 0755 "$SSHDIR"
state() { snap "$SSHDIR"; stat -c '%n %y' "$SSHDIR" "$AK"; }
before=$(state)
open_keys
key_action 1 Edit
step "$(t_edit 1)" keep; box=$STEP
close_keys
run_luser # a message box would be an unscripted dialog
assert_init "$box" "$ED1 a"
assert_eq "$(state)" "$before" "file and directory unchanged"
assert_stat "$AK" "644 alice:alice"
assert_stat "$SSHDIR" "755 alice:alice"

pass
