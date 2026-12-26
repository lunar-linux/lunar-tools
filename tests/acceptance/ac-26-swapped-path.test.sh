#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-26: a path swapped during editing cannot redirect the write
printf 'secret\n' > /etc/target
chmod 0644 /etc/target
mkdir /etc/targetdir
chmod 0755 /etc/targetdir
printf 'secret\n' > /etc/targetdir/authorized_keys

LINK_DIR="/home/alice/.ssh is a symbolic link. Refusing to manage SSH keys through it."
LINK_AK="/home/alice/.ssh/authorized_keys is a symbolic link. Refusing to manage SSH keys through it."

check() { # check HOOK ERROR
  before=$(snap /etc/target /etc/targetdir)
  new_run
  open_keys
  step "$T_KEYS" pick "[new]"
  step "$T_ADD" typed "$ED1 a" "$1"
  step "$T_ERR" msg; err=$STEP
  step_rest
  run_luser
  assert_msg "$err" "$2"
  assert_eq "$(snap /etc/target /etc/targetdir)" "$before" "link target unchanged"
}
for target in /etc/target /etc/targetdir; do
  CASE="authorized_keys -> $target"
  reset_ssh; put_keys "$RSA1 x"
  check "rm -f $AK; ln -s $target $AK" "$LINK_AK"

  CASE=".ssh -> $target"
  reset_ssh; put_keys "$RSA1 x"
  check "rm -rf $SSHDIR; ln -s $target $SSHDIR" "$LINK_DIR"

  CASE=".ssh created as link -> $target"
  reset_ssh
  check "ln -s $target $SSHDIR" "$LINK_DIR"
done

pass
