#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-9: a duplicate key is refused on add
put_keys "$ED1 alice@laptop" "$RSA1"
before=$(snap "$SSHDIR")
check() { # check LINE ERROR
  CASE="add '$1'"
  new_run
  open_keys
  add_box "$1"
  step "$T_ERR" msg; err=$STEP
  step "$T_ADD" cancel; again=$STEP
  close_keys
  run_luser
  assert_msg "$err" "$2"
  assert_init "$again" "$1"
  assert_eq "$(snap "$SSHDIR")" "$before" "authorized_keys unchanged"
}
check "$ED1 alice@new" "This key is already in the list (alice@laptop)."
check "from=\"10.0.0.*\" $ED1" "This key is already in the list (alice@laptop)."
check "$RSA1 work" "This key is already in the list (no comment)."

pass
