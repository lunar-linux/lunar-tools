#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-6: rejected input in the add box
INPUTS=(
  ""
  "   "
  "-----BEGIN OPENSSH PRIVATE KEY-----"
  "ssh-dss AAAAB3NzaC1kc3M= old"
  "ssh-ed25519-cert-v01@openssh.com AAAA x"
  "ssh-ed25519 AAAAC3Nz"
  "$CUT_SHORT"
  "ssh-rsa ${ED1#* }"
  "ssh-ed25519"
  "garbage"
)
ERRORS=(
  "No key entered."
  "No key entered."
  "This is a private key. Paste the public key (.pub) instead."
  "Unsupported key type: ssh-dss"
  "Unsupported key type: ssh-ed25519-cert-v01@openssh.com"
  "Not a valid SSH public key."
  "Not a valid SSH public key."
  "Not a valid SSH public key."
  "Not a valid SSH public key."
  "Not a valid SSH public key."
)

put_keys "$ED1 a"
before=$(snap "$SSHDIR")
for i in "${!INPUTS[@]}"; do
  CASE="input '${INPUTS[$i]}'"
  new_run
  open_keys
  add_box "${INPUTS[$i]}"
  step "$T_ERR" msg
  err=$STEP
  step "$T_ADD" cancel
  again=$STEP
  close_keys
  run_luser
  assert_msg "$err" "${ERRORS[$i]}"
  assert_init "$again" "${INPUTS[$i]}"
  assert_eq "$(snap "$SSHDIR")" "$before" "authorized_keys unchanged"
done

pass
