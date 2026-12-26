#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-24: a failed save leaves the old file intact
mkdir /small/alice
chown alice:alice /small/alice
chmod 0755 /small/alice
usermod -d /small/alice alice
SSHDIR=/small/alice/.ssh
AK=$SSHDIR/authorized_keys
put_keys "$ED1 a"
dd if=/dev/zero of=/small/filler bs=1k 2>/dev/null || true
if dd if=/dev/zero of=/small/probe bs=1k count=4 2>/dev/null; then
  fail "test setup: /small is not full"
fi
rm -f /small/probe
before=$(snap "$SSHDIR")

open_keys
add_box "$RSA1 b"
step "$T_ERR" msg; err=$STEP
step_rest
run_luser
text=$(dlg "$err" norm)
prefix="Could not save the SSH keys for alice:"
assert_eq "${text:0:${#prefix}}" "$prefix" "start of the error"
assert_contains "${text:${#prefix}}" "No space left on device" "system's reason"
assert_eq "$(snap "$SSHDIR")" "$before" "file unchanged and no temporary file in .ssh"

pass
