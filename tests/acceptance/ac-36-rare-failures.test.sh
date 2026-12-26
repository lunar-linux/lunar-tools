#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-36: messages for rare failures
put_keys "$ED1 a"
before=$(snap "$AK")

CASE="dd fails"
dd_path=$(readlink -f "$(command -v dd)")
mv "$dd_path" "$dd_path.real"
printf '#!/bin/sh\nexit 1\n' > "$dd_path"
chmod 0755 "$dd_path"
open_props alice
step "$T_PROPS" pick "SSH keys"; props=$STEP
step "$T_ERR" msg; err=$STEP
close_all
run_luser
assert_sshkeys_row "$props" "unavailable"
assert_msg "$err" "Could not read /home/alice/.ssh/authorized_keys."
assert_eq "$(snap "$AK")" "$before" "authorized_keys unchanged"
mv "$dd_path.real" "$dd_path"

CASE="temporary directory disappears"
# a directory of its own, since the harness files live in /tmp
sed -i 's|^TMPDIR=.*|TMPDIR=/var/tmp/lunar-tmp|' /etc/lunar/config
mkdir /var/tmp/lunar-tmp
new_run
open_keys
step "$T_KEYS" pick "[new]"
step "$T_ADD" typed "$ED2 b" "rm -rf /var/tmp/lunar-tmp"
step "$T_ERR" msg; err=$STEP
step_rest
run_luser
assert_msg "$err" "Could not create a temporary file."
assert_eq "$(snap "$AK")" "$before" "authorized_keys unchanged"

pass
