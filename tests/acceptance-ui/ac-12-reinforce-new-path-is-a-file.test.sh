#!/bin/bash
# AC-12: no question when the new home path already exists as a file
. "$(dirname "$0")/helpers.sh"
echo other > /srv/old
open_user alice
step " alice (UID 1000, group alice) " pick Details
fill " Details for alice " "Home directory=/srv/old"
step " Change alice? " yes
close_user alice
run_luser
assert_summarised
assert_eq "$(pw alice 6)" /srv/old "home setting"
assert_eq "$(cat /srv/old)" other "file untouched"
[ -d /home/alice ] || fail "/home/alice is gone"
pass
