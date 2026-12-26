#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-27: root, a system user, a locked user and a user just created through UserAdd
useradd -r -m -d /var/lib/svc -s /usr/sbin/nologin svc
useradd -m -s /bin/bash locked
passwd -l locked >/dev/null

saved_for() { # saved_for USER HOME
  [ -f "$2/.ssh/authorized_keys" ] || fail "no authorized_keys for $1"
  assert_lines "$2/.ssh/authorized_keys" "$ED1 $1"
  assert_eq "$(stat -c %U "$2/.ssh/authorized_keys")" "$1" "owner of authorized_keys"
  assert_eq "$(stat -c %U "$2/.ssh")" "$1" "owner of .ssh"
}
ssh_add_steps() { # from the property menu of USER
  step "$T_PROPS" pick SSHKEYS
  step " SSH keys for $1 " pick "[new]"
  step " Add an SSH key for $1 " typed "$ED1 $1"
  step " SSH keys for $1 " cancel
}

for u in root svc locked; do
  CASE=$u
  home=$(getent passwd "$u" | cut -d: -f6)
  new_run
  open_props "$u"
  ssh_add_steps "$u"
  close_all
  run_luser # an extra message would be an unscripted dialog
  saved_for "$u" "$home"
done
assert_eq "$(getent passwd root | cut -d: -f6)" "/root" "root home"

CASE="user created through UserAdd"
new_run
step "$T_MAIN" pick "UserAdd"
step " Normal user ID for user ? " pick "Normal"
step " Enter the username to add " typed "carol"
step " Enter the primary group name for carol " pick "[new]"
step " Enter the groupname to add " typed "carol"
step " Home directory " pick "C"
step " About to execute command " yes   # groupadd
step " Results " results
step " About to execute command " yes   # useradd
step " Results " results
ssh_add_steps carol
props=$((STEP - 3))
step "$T_PROPS" cancel
step "$T_MAIN" cancel
run_luser
assert_sshkeys_row "$props" "none"
saved_for carol /home/carol

pass
