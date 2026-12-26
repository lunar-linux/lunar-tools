#!/bin/bash
# AC-13: the user's own group is renamed when its GID differs from the UID
. "$(dirname "$0")/helpers.sh"
groupmod -g 1500 alice
chown -R alice:alice /home/alice
assert_eq "$(id -u alice):$(id -g alice)" 1000:1500 "setup"
open_user alice
step " alice (UID 1000, group alice) " pick Details
fill " Details for alice " Username=alicia
step " Change alice? " yes
step " alicia (UID 1000, group alicia) " cancel
leave_users
run_luser
assert_summarised
assert_no_user alice
assert_no_group alice
assert_eq "$(pw alicia 3):$(pw alicia 4)" 1000:1500 "UID and primary GID"
assert_eq "$(gr alicia 3)" 1500 "GID of the renamed group"
pass
