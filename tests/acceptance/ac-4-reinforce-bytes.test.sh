#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-4: existing lines stay byte for byte the same: leading and trailing
# whitespace, backslashes, CRLF endings, and no final newline
OLD="  # indented comment  "$'\n'"   "$'\n'"# back\\slash \\n \\"$'\n'$'\t'"$ED1 a  "$'\n'"# crlf"$'\r\n'"  garbage\\  "
put_raw "$OLD"
open_keys
add_box "$ED2 b"
close_keys
run_luser
assert_content "$AK" "$OLD"$'\n'"$ED2 b"$'\n'

pass
