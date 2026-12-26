#!/bin/bash
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/helpers-long.sh"

# AC-31: a line of 16383 characters is saved completely (real dialog on a pty)
line=$(long_line "$ED1 " 16383)
assert_eq "${#line}" 16383 "test fixture: line length"
printf '%s\n' "$line" > /tmp/keys/long.pub
ssh-keygen -l -f /tmp/keys/long.pub >/dev/null || fail "test fixture: long key is not valid"

open_keys
step "$T_KEYS" pick "[new]"
close_keys # no error or other message is scripted
run_luser_live "$T_ADD" "$line"
live_report

[ -f "$AK" ] || fail "authorized_keys was not created"
assert_eq "$(wc -c < "$AK")" 16384 "size of authorized_keys"
assert_lines "$AK" "$line"

pass
