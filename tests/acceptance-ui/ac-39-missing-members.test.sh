#!/bin/bash
# AC-39: Group members without an account
. "$(dirname "$0")/helpers.sh"
usermod -c "Alice Smith,101,555-1,555-2,info" alice
usermod -c "Bob Jones" bob
groupadd -g 1004 devs
# accounts that are gone leave their names behind, here not in sorted order
sed -i 's/^devs:.*/devs:x:1004:alice,olduser,gone/' /etc/group
sed -i 's/^devs:.*/devs:!::alice,olduser,gone/' /etc/gshadow
assert_eq "$(gr devs 4)" alice,olduser,gone "fixture: members"
assert_no_user olduser
assert_no_user gone
save_state
G=" devs (GID 1004) "
C=" Members of devs "
LINE="Removed, no such user: gone, olduser"

open_devs() { restore_state; new_run; open_group devs; step "$G" pick Members; }
leave() { step "$G" cancel; leave_groups; run_luser; }
# change TICKS: tick, accept the summary
change() {
  open_devs
  step "$C" check "$1"; list=$STEP
  step " Change devs? " yes; sum=$STEP
  leave
  assert_summarised
}

CASE="checklist and tick bob"
change "+bob"
# alice, then the other normal users, then the system accounts
want=$(echo alice:on
  awk -F: '$1 != "alice" { print ($3 == 0 || ($3 >= 1000 && $3 <= 60000)) ? 0 : 1, $1 }' /etc/passwd \
    | sort -k1,1n -k2,2 | awk '{ print $2 ":off" }')
assert_eq "$(checks $list)" "$want" "checklist, without olduser and gone"
while IFS=: read -r name _ _ _ gecos _; do
  full=$(echo ${gecos%%,*})
  assert_eq "$(row $list "$name")" "$full" "description of $name"
done < <(set -f; cat /etc/passwd)
assert_eq "$(row $list alice)" "Alice Smith" "description of alice"
assert_eq "$(row $list bob)" "Bob Jones" "description of bob"
assert_line $sum "$LINE"
assert_eq "$(members devs)" alice,bob "members"

CASE="only an existing member unticked"
change "-alice +bob"
assert_line $sum "$LINE"
assert_eq "$(members devs)" bob "members"

CASE="none ticked"
change "-*"
assert_line $sum "$LINE"
assert_eq "$(members devs)" "" "members"

CASE="OK without a change"
open_devs
before=$(snapshot)
step "$C" ok
leave   # a summary would be an unscripted dialog
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing changes"
assert_eq "$(gr devs 4)" alice,olduser,gone "all three names are kept"

CASE="no missing members"
restore_state
sed -i 's/^devs:.*/devs:x:1004:alice/' /etc/group
sed -i 's/^devs:.*/devs:!::alice/' /etc/gshadow
save_state
change "+bob"
assert_no_text $sum "Removed, no such user"
assert_eq "$(members devs)" alice,bob "members"
pass
