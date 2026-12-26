#!/bin/bash
# AC-17: a group whose name is part of a current group's name is still listed
. "$(dirname "$0")/helpers.sh"
getent group adm >/dev/null || groupadd -r adm
groupadd lpadmin
usermod -G lpadmin alice
want=$(echo lpadmin:on; cut -d: -f1 /etc/group | grep -vxF -e alice -e lpadmin | sort | sed 's/$/:off/')
open_user alice
step " alice (UID 1000, group alice) " pick Groups
step " Groups for alice " cancel; list=$STEP
close_user alice
run_luser
assert_eq "$(checks $list)" "$want" "checklist"
assert_no_cmds
pass
