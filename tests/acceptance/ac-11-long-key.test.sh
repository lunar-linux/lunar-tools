#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-11: a key line longer than 2048 characters is not cut off (real dialog input box on a pty)
# about 2200 characters: longer than 2048, and below the length (between 2600 and
# 2700) at which Debian trixie's dialog 1.3 segfaults on its own
line="$RSA1 $(printf '%01800d' 0 | tr 0 c)END"
[ "${#line}" -gt 2048 ] && [ "${#line}" -lt 2500 ] || fail "test fixture: line length ${#line}"
printf '%s\n' "$line" > /tmp/keys/long.pub
ssh-keygen -l -f /tmp/keys/long.pub >/dev/null || fail "test fixture: long key is not valid"

reset_ssh
open_keys
step "$T_KEYS" pick "[new]"
step "$T_ADD" paste "$line"$'\r'
close_keys
run_luser_pty
[ -f "$AK" ] || fail "authorized_keys was not created"
assert_eq "$(wc -c < "$AK")" "$(( ${#line} + 1 ))" "size of authorized_keys"
assert_lines "$AK" "$line"

pass
