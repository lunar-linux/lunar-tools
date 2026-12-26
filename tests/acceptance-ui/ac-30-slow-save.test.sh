#!/bin/bash
# AC-30: saving as alice that takes longer than 5 seconds
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/helpers-more.sh"
. "$(dirname "$0")/helpers-slow-save.sh"

CASE="saving hangs"
slow_writes 30
delete_slowly

CASE="saving would succeed after about 7 seconds"
slow_writes 7 then-real
delete_slowly
sleep 8   # nothing left behind may finish the save later
assert_eq "$(state)" "$before" "key file still unchanged"
pass
