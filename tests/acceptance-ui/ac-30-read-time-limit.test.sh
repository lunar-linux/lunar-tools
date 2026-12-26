#!/bin/bash
# AC-30: a read that would succeed after about 7 seconds is over the limit
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/helpers-more.sh"
T=" alice (UID 1000, group alice) "
put_keys alice "$(genkey a1)" "$(genkey a2)"

CASE="reading takes 7 seconds, then succeeds"
stub_dd 7 then-real
time_dialogs
go_users
step "$T_USERS" pick alice; list=$STEP
step "$T" cancel; screen=$STEP
leave_users
run_luser_long
assert_row $screen "SSH keys" unavailable
[ -s /ddlog/calls ] || fail "the dd stub was never run"
assert_eq "$(sort -u /ddlog/calls)" "1000 1000" "UID and real UID of every read"
took=$(($(shown_at $screen) - $(shown_at $list)))
[ "$took" -le 10000 ] || fail "the screen took $took ms"
pass
