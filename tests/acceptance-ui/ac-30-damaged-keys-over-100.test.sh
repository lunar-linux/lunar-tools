#!/bin/bash
# AC-30: with more than 100 lines a damaged key is listed like a normal one, and
# the menu of that key says [invalid]
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/helpers-more.sh"
T=" alice (UID 1000, group alice) "
K=" SSH keys for alice "
GOOD=$(genkey good)

# view N...: open the key list and the menu of each numbered key
view() {
  new_run
  before=$(sha256sum /home/alice/.ssh/authorized_keys)
  open_user alice
  step "$T" pick "SSH keys"
  menus=()
  local n
  for n in "$@"; do
    step "$K" pick "$n"; list=$STEP
    step " SSH key $n for alice " cancel; menus+=("$STEP")
  done
  step "$K" cancel
  close_user alice
  run_luser_long
  assert_eq "$(sha256sum /home/alice/.ssh/authorized_keys)" "$before" "file unchanged"
}
says_invalid() { # says_invalid STEP
  grep -qF -e "[invalid]" "$DLG/log/$(cat "$DLG/steps/$1/call")/args"
}

CASE="101 damaged keys"
put_keys alice "$(damaged_keys 101)"
view 1 101
assert_tags $list "[new]" $(seq 101)
for i in $(seq 101); do
  assert_eq "$(row $list "$i")" "ssh-ed25519 k$i" "label of key $i"
done
for m in "${menus[@]}"; do
  says_invalid "$m" || fail "the menu at step $m does not say [invalid]"
done

CASE="a real key and 100 damaged ones"
put_keys alice "$GOOD" "$(damaged_keys 100)"
view 1 2
assert_eq "$(row $list 1)" "ssh-ed25519 good" "label of the real key"
assert_eq "$(row $list 2)" "ssh-ed25519 k1" "label of a damaged key"
says_invalid "${menus[0]}" && fail "the menu of the real key says [invalid]"
says_invalid "${menus[1]}" || fail "the menu of the damaged key does not say [invalid]"

CASE="100 lines: the list itself says [invalid]"
put_keys alice "$(damaged_keys 100)"
view 1
for i in 1 100; do
  label=$(row $list $i)
  assert_eq "${label:0:10}" "[invalid] " "start of the label of key $i"
done
says_invalid "${menus[0]}" || fail "the menu of the damaged key does not say [invalid]"
pass
