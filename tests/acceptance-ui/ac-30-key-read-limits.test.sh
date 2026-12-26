#!/bin/bash
# AC-30: Limits when reading keys
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/helpers-more.sh"
T=" alice (UID 1000, group alice) "
AK=/home/alice/.ssh/authorized_keys

# screen: open alice's screen and leave; sets $screen, $list
screen() {
  new_run
  go_users
  step "$T_USERS" pick alice; list=$STEP
  step "$T" cancel; screen=$STEP
  leave_users
  run_luser_long
}

CASE="1048577 bytes"
sized_keys alice 1048577
before=$(sha256sum "$AK")
new_run
open_user alice
step "$T" pick "SSH keys"; screen=$STEP
step " SSH key error " ok; err=$STEP
close_user alice
run_luser_long
assert_row $screen "SSH keys" unavailable
assert_eq "$(dlg $err type)" msgbox "dialog type"
assert_eq "$(dlg $err norm)" "$AK is larger than 1 MB." "message"
assert_eq "$(sha256sum "$AK")" "$before" "file unchanged"

CASE="exactly 1048576 bytes"
sized_keys alice 1048576
new_run
open_user alice
step "$T" pick "SSH keys"; screen=$STEP
step " SSH keys for alice " cancel; keys=$STEP
close_user alice
run_luser_long
assert_row $screen "SSH keys" "1 key"
assert_tags $keys "[new]" 1

CASE="101 damaged keys"
put_keys alice "$(damaged_keys 101)"
screen
assert_row $screen "SSH keys" "101 keys"
assert_row $list alice "- - 101 SSH keys"

CASE="100 damaged keys"
put_keys alice "$(damaged_keys 100)"
screen
assert_row $screen "SSH keys" "0 keys, 100 invalid"

put_keys alice "$(genkey a1)" "$(genkey a2)"
CASE="reading takes 2 seconds"
stub_dd 2 then-real
screen
[ -s /ddlog/calls ] || fail "the dd stub was never run"
assert_row $screen "SSH keys" "2 keys"

CASE="reading takes longer than 5 seconds"
stub_dd 30
time_dialogs
screen
assert_row $screen "SSH keys" unavailable
[ -s /ddlog/calls ] || fail "the dd stub was never run"
assert_eq "$(sort -u /ddlog/calls)" "1000 1000" "UID and real UID of every read"
# from choosing alice in the list to her screen being shown
took=$(($(shown_at $screen) - $(shown_at $list)))
[ "$took" -le 10000 ] || fail "the screen took $took ms"
pass
