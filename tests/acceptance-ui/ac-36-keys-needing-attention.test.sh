#!/bin/bash
# AC-36: Keys that need attention in the user list
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/helpers-more.sh"
K1=$(genkey k1)
K2=$(genkey k2)
SSH=/home/alice/.ssh
AK=$SSH/authorized_keys
save_state

reset() { restore_state; rm -f "$DLG/stubs/dd"; }
disable_alice() { usermod -e 1 alice; }

# listed EXPECTED: the text of alice's row in the user list
listed() {
  new_run
  go_users
  step "$T_USERS" cancel; local list=$STEP
  step "$T_MAIN" cancel
  run_luser_long
  assert_row "$list" alice "$1"
}

# the fixtures
fix_symlink()  { put_keys alice "$K1"; mv "$AK" /srv/keys; ln -s /srv/keys "$AK"; }
fix_dirlink()  { put_keys alice "$K1"; mv "$SSH" /srv/dotssh; ln -s /srv/dotssh "$SSH"; }
fix_hardlink() { put_keys alice "$K1"; ln "$AK" /home/alice/second; }
fix_big()      { sized_keys alice 1048577; }
fix_slow()     { put_keys alice "$K1"; stub_dd 30; }
fix_nohome()   { rm -rf /home/alice; }
fix_mixed()    { put_keys alice "$K1" "not a key" "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ5D"; }
fix_twoone()   { put_keys alice "$K1" "$K2" "not a key"; }
fix_invalid()  { put_keys alice "not a key"; }
fix_damaged()  { put_keys alice "$(damaged_keys 100)"; }

for spec in \
  "symlink|keys unreadable" \
  "dirlink|keys unreadable" \
  "hardlink|keys unreadable" \
  "big|keys unreadable" \
  "slow|keys unreadable" \
  "nohome|" \
  "mixed|1 SSH key, 2 invalid" \
  "twoone|2 SSH keys, 1 invalid" \
  "invalid|0 SSH keys, 1 invalid" \
  "damaged|0 SSH keys, 100 invalid"; do
  IFS='|' read -r fix want <<<"$spec"
  CASE="$fix"
  reset; "fix_$fix"
  listed "- - ${want:--}"
  CASE="$fix, disabled user"
  disable_alice
  listed "- - disabled"
done

CASE="after the full name and groups"
reset; fix_symlink
usermod -c "Alice Smith" -G audio alice
listed "Alice Smith audio keys unreadable"
pass
