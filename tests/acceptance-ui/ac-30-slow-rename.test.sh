#!/bin/bash
# AC-30: the last step of a save, putting the new file in place, takes too long.
# The file must still be unchanged afterwards, not only when the error is shown.
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/helpers-more.sh"
. "$(dirname "$0")/helpers-slow-save.sh"

CASE="putting the new file in place would succeed after about 7 seconds"
slow_writes 7 then-real mv cp ln
delete_slowly
sleep 8   # nothing left behind may finish the save later
assert_eq "$(state)" "$before" "key file still unchanged"
pass
