#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-35: control characters are shown as spaces in the key list
put_raw "$ED1 a"$'\t'"b"$'\n'"x"$'\e'"y"$'\n'
before=$(snap "$AK")
open_keys
step "$T_KEYS" cancel; list=$STEP
close_all
run_luser
assert_keylist "$list" "ssh-ed25519  a b" "[invalid] x y"
assert_eq "$(snap "$AK")" "$before" "authorized_keys unchanged"

pass
