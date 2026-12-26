#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-21: unsafe or missing paths are refused
printf 'secret\n' > /etc/target
mkdir /etc/targetdir
printf 'secret\n' > /etc/targetdir/authorized_keys

watched() { snap /home /etc/target /etc/targetdir /etc/nothing; }
check() { # check ERROR
  before=$(watched)
  new_run
  open_props alice
  step "$T_PROPS" pick "SSH keys"; props=$STEP
  step "$T_ERR" msg; err=$STEP
  close_all # the next dialog after the error is the property menu again
  run_luser
  assert_sshkeys_row "$props" "unavailable"
  assert_msg "$err" "$1"
  assert_eq "$(watched)" "$before" "nothing changed or created on disk"
}
fresh() {
  rm -rf "$AHOME"
  mkdir "$AHOME"
  chown alice:alice "$AHOME"
  chmod 0755 "$AHOME"
}
LINK_DIR="/home/alice/.ssh is a symbolic link. Refusing to manage SSH keys through it."
LINK_AK="/home/alice/.ssh/authorized_keys is a symbolic link. Refusing to manage SSH keys through it."

CASE="home does not exist"; rm -rf "$AHOME"
check "Home directory /home/alice does not exist."
CASE=".ssh is a symlink"; fresh; ln -s /etc/targetdir "$SSHDIR"
check "$LINK_DIR"
CASE=".ssh is a file"; fresh; echo x > "$SSHDIR"
check "/home/alice/.ssh is not a directory."
CASE="authorized_keys is a symlink"; fresh; mk_sshdir; ln -s /etc/target "$AK"
check "$LINK_AK"
CASE="authorized_keys is a dangling symlink"; fresh; mk_sshdir; ln -s /etc/nothing "$AK"
check "$LINK_AK"
CASE="authorized_keys is a directory"; fresh; mk_sshdir; mkdir "$AK"
check "/home/alice/.ssh/authorized_keys is not a regular file."
CASE="authorized_keys is a FIFO"; fresh; mk_sshdir; mkfifo "$AK"
check "/home/alice/.ssh/authorized_keys is not a regular file."
CASE="authorized_keys is a hard link"; fresh; mk_sshdir; ln /etc/target "$AK"
check "/home/alice/.ssh/authorized_keys has more than one hard link. Refusing to manage SSH keys through it."

pass
