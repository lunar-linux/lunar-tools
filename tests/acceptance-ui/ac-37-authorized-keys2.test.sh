#!/bin/bash
# AC-37: authorized_keys2
. "$(dirname "$0")/helpers.sh"
K1=$(genkey k1)
T=" alice (UID 1000, group alice) "
SSH=/home/alice/.ssh
AK=$SSH/authorized_keys
AK2=$SSH/authorized_keys2
KEYS=" SSH keys for alice "
WARN=" SSH key warning "
MSG="$AK2 is not empty. sshd may accept keys from it, but luser does not show or change them."
save_state

# mk2 CONTENT: alice's authorized_keys2
mk2() {
  mkdir -p "$SSH"
  printf '%s' "$1" > "$AK2"
  chmod 700 "$SSH"
  chmod 600 "$AK2"
  chown -R alice:alice "$SSH"
}

# view LIST-TEXT ROW WARN(yes|no): the list, the screen and the key list
view() {
  new_run
  before=$(snapshot)
  go_users
  step "$T_USERS" pick alice; local list=$STEP
  step "$T" pick "SSH keys"; local screen=$STEP
  local warn=
  if [ "$3" = yes ]; then step "$WARN" ok; warn=$STEP; fi
  step "$KEYS" cancel
  close_user alice
  run_luser
  assert_row "$list" alice "- - ${1:--}"
  assert_row "$screen" "SSH keys" "$2"
  if [ -n "$warn" ]; then
    assert_eq "$(dlg "$warn" type)" msgbox "warning dialog type"
    assert_eq "$(dlg "$warn" norm)" "$MSG" "warning"
  fi
  assert_eq "$(snapshot)" "$before" "nothing changes"
}

CASE="keys2 and one key"
restore_state; put_keys alice "$K1"; mk2 "$K1"$'\n'
view "1 SSH key, authorized_keys2" "1 key, authorized_keys2" yes

CASE="keys2 and no authorized_keys"
restore_state; mk2 "$K1"$'\n'
view "authorized_keys2" "none, authorized_keys2" yes

CASE="keys2 that is not a key, with an invalid line in authorized_keys"
restore_state; put_keys alice "$K1" "not a key"; mk2 "x"
view "1 SSH key, 1 invalid, authorized_keys2" "1 key, 1 invalid, authorized_keys2" yes

CASE="no keys2"
restore_state; put_keys alice "$K1"
view "1 SSH key" "1 key" no

CASE="empty keys2"
restore_state; put_keys alice "$K1"; mk2 ""
view "1 SSH key" "1 key" no

CASE="empty keys2 and no authorized_keys"
restore_state; mk2 ""
view "" "none" no

# the list text of other states gets the suffix too
# listed EXPECTED
listed() {
  new_run
  go_users
  step "$T_USERS" cancel; local list=$STEP
  step "$T_MAIN" cancel
  run_luser
  assert_row "$list" alice "$1"
}
CASE="full name and group"
restore_state; mk2 "$K1"$'\n'
usermod -c "Alice Smith" -G audio alice
listed "Alice Smith audio authorized_keys2"

CASE="unreadable authorized_keys"
restore_state; mk2 "$K1"$'\n'
ln -s /etc/hostname "$AK"
listed "- - keys unreadable, authorized_keys2"

CASE="unreadable authorized_keys, the user screen"
new_run
before=$(snapshot)
open_user alice
step "$T" cancel; screen=$STEP
leave_users
run_luser
assert_row "$screen" "SSH keys" "unavailable, authorized_keys2"
assert_eq "$(snapshot)" "$before" "nothing changes"

CASE="warning once per opening, not on every key list"
restore_state; new_run
put_keys alice "$K1"; mk2 "$K1"$'\n'
open_user alice
step "$T" pick "SSH keys"
step "$WARN" ok
step "$KEYS" pick 1
step " SSH key 1 for alice " cancel
step "$KEYS" cancel       # a second warning before this list would fail here
step "$T" pick "SSH keys"
step "$WARN" ok; again=$STEP
step "$KEYS" cancel
close_user alice
run_luser
assert_eq "$(dlg $again norm)" "$MSG" "warning when opened again"
CASE="disabled user"
restore_state; put_keys alice "$K1"; mk2 "$K1"$'\n'
usermod -e 1 alice
listed "- - disabled, authorized_keys2"
pass
