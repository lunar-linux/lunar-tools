#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-27: root, a system user, a locked user and a user just created in luser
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
  step "$T_PROPS" pick "SSH keys"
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

CASE="user created in luser"
new_run
T_PROPS=" carol (UID $(($(id -u locked) + 1)), group carol) "
step "$T_MAIN" pick "Users"
step "$T_USERS" pick "[new]"
step " Add a user " typed $'carol\n\n\n/bin/bash\n\n'
step " Groups for carol " typed ""
step " Create user carol? " yes
ssh_add_steps carol
props=$((STEP - 3))
close_all
run_luser
assert_sshkeys_row "$props" "none"
saved_for carol /home/carol

pass
