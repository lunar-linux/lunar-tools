#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-7: working without ssh-keygen
rm "$(command -v ssh-keygen)"
hash -r
! command -v ssh-keygen >/dev/null || fail "test setup: ssh-keygen still present"

reset_ssh
open_keys
add_box "$ED1 a"
add_box "ssh-dss AAAAB3NzaC1kc3M="
step "$T_ERR" msg; dss=$STEP
step "$T_ADD" typed "ssh-ed25519 AAAAC3Nz"
step "$T_ERR" msg; short=$STEP
step "$T_ADD" typed "ssh-rsa ${ED1#* }"
step "$T_ERR" msg; mismatch=$STEP
step "$T_ADD" typed "$CUT_SHORT"
key_action 1 Delete
step "$T_CONFIRM" no; confirm=$STEP
close_keys
run_luser
assert_msg "$dss" "Unsupported key type: ssh-dss"
assert_msg "$short" "Not a valid SSH public key."
assert_msg "$mismatch" "Not a valid SSH public key."
assert_lines "$AK" "$ED1 a" "$CUT_SHORT"
text=$(dlg "$confirm" text)
case "$text" in
  *Fingerprint:*) fail "delete confirmation has a Fingerprint: line without ssh-keygen: $text" ;;
esac

pass
