#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-28: the password mismatch message is shown
matches() { # matches PASSWORD: is it alice's password?
  perl -e '$h = (split /:/, `getent shadow alice`)[1]; chomp $h; $c = crypt($ARGV[0], $h); exit((defined $c && $c eq $h) ? 0 : 1)' "$1"
}
! matches 'Third-pass-33' || fail "test setup: password already set"

open_props alice
step "$T_PROPS" pick PASSWORD
step " Password options " pick Change
step "text:New Password:" typed 'First-pass-11'
step "text:Verify Password:" typed 'Other-pass-22'
step '*any' msg; msg=$STEP
step "text:New Password:" typed 'Third-pass-33'
step "text:Verify Password:" typed 'Third-pass-33'
close_all
run_luser
assert_msg "$msg" "Passwords did not match, please enter again."
matches 'Third-pass-33' || fail "the matching password was not set: $(getent shadow alice | cut -d: -f2)"

pass
