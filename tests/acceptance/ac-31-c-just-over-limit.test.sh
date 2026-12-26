#!/bin/bash
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/helpers-long.sh"

# AC-31: one character above the limit is refused (scripted input box)
line=$(long_line "$ED1 " 16384)
assert_eq "${#line}" 16384 "test fixture: line length"

open_keys
add_box "$line"
step "$T_ERR" msg; err=$STEP
step_rest # whatever box follows is cancelled
run_luser

assert_msg "$err" "This line is too long (16383 characters at most)."
[ ! -s "$AK" ] || fail "something was saved: $(wc -c < "$AK") bytes"

pass
