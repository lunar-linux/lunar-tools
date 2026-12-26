#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-2: key list content and order
put_keys "# my keys" "$ED1 alice@laptop" "" "$RSA1" "from=\"10.0.0.*\" $ED2 backup"
open_keys
step "$T_KEYS" cancel
at=$STEP
close_all
run_luser
assert_keylist "$at" "ssh-ed25519  alice@laptop" "ssh-rsa  (no comment)" "ssh-ed25519  backup  [options]"

for CASE in "empty file" "missing file" "no .ssh"; do
  reset_ssh
  case "$CASE" in
    "empty file") put_raw "" ;;
    "missing file") mk_sshdir ;;
  esac
  new_run
  open_keys
  step "$T_KEYS" cancel
  at=$STEP
  close_all
  run_luser
  assert_keylist "$at"
done

pass
