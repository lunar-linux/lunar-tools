#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-1: the user's screen shows an SSH keys row with a count
check() { # check VALUE
  new_run
  open_props alice
  step "$T_PROPS" cancel
  at=$STEP
  step "$T_USERS" cancel
  step "$T_MAIN" cancel
  run_luser
  assert_sshkeys_row "$at" "$1"
}
CASE="no .ssh directory";              reset_ssh; check "none"
CASE=".ssh exists, no file";           reset_ssh; mk_sshdir; check "none"
CASE="empty file";                     put_raw ""; check "none"
CASE="only comments and blank lines";  put_keys "# one" "" "  # two" "   "; check "none"
CASE="one key";                        put_keys "$ED1 a"; check "1 key"
CASE="two keys";                       put_keys "$ED1 a" "$RSA1 b"; check "2 keys"
CASE="the same key twice";             put_keys "$ED1 a" "$ED1 a"; check "2 keys"
CASE="two keys and garbage";           put_keys "$ED1 a" "$RSA1 b" "garbage"; check "2 keys, 1 invalid"
CASE="only garbage";                   put_keys "garbage"; check "0 keys, 1 invalid"

pass
