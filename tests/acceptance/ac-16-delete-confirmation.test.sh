#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-16: delete asks first, with No preselected
fp=$(ssh-keygen -l -f /tmp/keys/ed1.pub | awk '{print $2}')
case "$fp" in SHA256:*) ;; *) fail "test fixture: unexpected fingerprint '$fp'" ;; esac

put_keys "$ED1 alice@laptop"
before=$(snap "$SSHDIR")
for CASE in no esc; do
  new_run
  open_keys
  key_action 1 Delete
  step "$T_CONFIRM" "$([ "$CASE" = no ] && echo no || echo esc)"; confirm=$STEP
  step "$T_KEYS" cancel; list=$STEP
  close_all
  run_luser
  assert_eq "$(dlg "$confirm" type)" "yesno" "confirmation dialog type"
  assert_eq "$(dlg "$confirm" defaultno)" "yes" "No is the default button"
  text=$(dlg "$confirm" norm)
  assert_contains "$text" "Delete this key for alice?" "confirmation question"
  assert_contains "$text" "Type: ssh-ed25519" "confirmation type"
  assert_contains "$text" "Comment: alice@laptop" "confirmation comment"
  assert_contains "$text" "Fingerprint: $fp" "confirmation fingerprint"
  assert_keylist "$list" "ssh-ed25519  alice@laptop"
  assert_eq "$(snap "$SSHDIR")" "$before" "authorized_keys unchanged"
done

pass
