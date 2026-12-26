#!/bin/bash
# AC-23: swapping one member for another is applied
. "$(dirname "$0")/helpers.sh"
groupadd -g 1004 devs
usermod -aG devs alice
G=" devs (GID 1004) "
open_group devs
step "$G" pick Members
step " Members of devs " check "-alice +bob"
step " Change devs? " yes
step "$G" cancel
leave_groups
run_luser
assert_summarised
assert_eq "$(members devs)" bob "members"
pass
