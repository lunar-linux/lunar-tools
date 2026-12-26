#!/bin/bash
# AC-25: 'Already done:' lists the completed commands only
. "$(dirname "$0")/helpers.sh"
echo 2 > "$DLG/fail_at"
open_user alice
step " alice (UID 1000, group alice) " pick Details
fill " Details for alice " Username=alicia
step " Change alice? " yes
step "$T_ERR" ok; err=$STEP
step "re: alicia \\(UID 1000, group alice\\) " cancel
leave_users
run_luser
assert_eq "$(wc -l < "$DLG/cmds")" 2 "two commands ran"
done_part=$(dlg $err norm)
done_part=${done_part#*Already done:}
assert_contains "$done_part" "$(sed -n 1p "$DLG/cmds")" "completed command"
assert_lacks "$done_part" "$(sed -n 2p "$DLG/cmds")" "the failed command was not done"
pass
