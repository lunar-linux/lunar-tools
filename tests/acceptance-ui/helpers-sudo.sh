# Shared by the sudo tests. Sourced after helpers.sh.
# shellcheck shell=bash
D=/etc/sudoers.d
rule_of() { echo "$1 ALL=(ALL:ALL) ALL"; }
sudo_can() { # what sudo itself says: yes or no
  if sudo -l -U "$1" 2>&1 | grep -q 'may run the following'; then echo yes; else echo no; fi
}
assert_rule() { # assert_rule USER: exactly the file luser writes, and it works
  assert_eq "$(cat "$D/luser-$1" 2>&1)" "$(rule_of "$1")" "sudo rule of $1"
  assert_eq "$(stat -c '%a %U:%G' "$D/luser-$1")" "440 root:root" "mode and owner of the rule"
  assert_eq "$(sudo_can "$1")" yes "sudo accepts the rule of $1"
  assert_eq "$(ls -A $D | grep -c '^\.luser')" 0 "no temporary file is left"
}
assert_no_rule() {
  [ ! -e "$D/luser-$1" ] || fail "$D/luser-$1 must not exist"
  assert_eq "$(sudo_can "$1")" no "sudo refuses $1"
}
begin() { restore_state; find /etc/sudoers.d -mindepth 1 -delete; new_run; }
hide_sudo() { mv "$(command -v sudo)" /root/sudo.hidden; }
