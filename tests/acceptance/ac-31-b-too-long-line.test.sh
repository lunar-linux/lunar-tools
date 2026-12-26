#!/bin/bash
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/helpers-long.sh"

# AC-31: a line of 17000 characters is refused, not cut (real dialog on a pty)
line=$(long_line "$ED1 " 17000)
assert_eq "${#line}" 17000 "test fixture: line length"

open_keys
step "$T_KEYS" pick "[new]"
step "$T_ERR" msg; err=$STEP
close_keys # a reopened add box is cancelled by the wrapper
run_luser_live "$T_ADD" "$line"
live_report

assert_msg "$err" "This line is too long (16383 characters at most)."
[ ! -s "$AK" ] || fail "something was saved: $(wc -c < "$AK") bytes"

pass
