#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-3: first key for a user without .ssh
reset_ssh
open_keys
add_box "$ED1 alice@laptop"
step "$T_KEYS" cancel
at=$STEP
close_all
run_luser # any message box would be an unscripted dialog and fail here
assert_stat "$SSHDIR" "700 alice:alice"
assert_stat "$AK" "600 alice:alice"
assert_lines "$AK" "$ED1 alice@laptop"
assert_keylist "$at" "ssh-ed25519  alice@laptop"

pass
