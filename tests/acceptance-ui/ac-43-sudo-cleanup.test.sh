#!/bin/bash
# AC-43: The sudo rule follows a rename and goes with the user
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/helpers-sudo.sh"
save_state
T=" alice (UID 1000, group alice) "
A=" alicia (UID 1000, group alicia) "

rename() {
  open_user alice
  step "$T" pick Details
  fill " Details for alice " Username=alicia
  step " Change alice? " yes; summary=$STEP
  step "$A" cancel; screen=$STEP
  leave_users
  run_luser
}

CASE="rename"
begin; rule_of alice > $D/luser-alice
rename
assert_line $summary "Move the sudo rule to $D/luser-alicia"
assert_row $screen Sudo "yes, with password"
assert_rule alicia
[ ! -e $D/luser-alice ] || fail "the old rule is still there"

CASE="rename without sudo, to a name with an old rule"
begin; rule_of alicia > $D/luser-alicia
rename
assert_line $summary "Remove the sudo rule $D/luser-alicia"
assert_row $screen Sudo no
assert_no_rule alicia

CASE="rename, rule changed by hand"
begin; echo 'alice ALL=(root) /usr/bin/id' > $D/luser-alice
rename
assert_line $summary "$D/luser-alice was changed by hand and is not updated."
assert_eq "$(cat $D/luser-alice)" 'alice ALL=(root) /usr/bin/id' "file unchanged"

CASE="another change keeps the rule"
begin; rule_of alice > $D/luser-alice; chmod 440 $D/luser-alice
open_user alice
step "$T" pick Details
fill " Details for alice " "Full name=Alice Smith"
step " Change alice? " yes; summary=$STEP
step "$T" cancel
leave_users
run_luser
assert_no_text $summary sudo
assert_rule alice

for row in "Keep home" "Delete home"; do
  CASE="delete: $row"
  begin; rule_of alice > $D/luser-alice; echo x > $D/luser-alice2.off
  open_user alice
  step "$T" pick Delete
  step " Delete alice " pick "$row"
  step " Delete user alice? " yes; summary=$STEP
  leave_users
  run_luser
  assert_line $summary "Remove the sudo rule $D/luser-alice"
  assert_no_user alice
  assert_eq "$(ls -A $D)" luser-alice2.off "only the rule of alice is gone"
done

CASE="delete declined"
begin; rule_of alice > $D/luser-alice; chmod 440 $D/luser-alice
open_user alice
step "$T" pick Delete
step " Delete alice " pick "Keep home"
step " Delete user alice? " no
step " Delete alice " cancel
step "$T" cancel
leave_users
run_luser
assert_rule alice

CASE="a new system user gets no old rule"
begin; rule_of svc1 > $D/luser-svc1
go_users
step "$T_USERS" system
step "$T_USERS" add; step " Add " pick "System user"
fill "$T_ADDSYS" Username=svc1
step " Create user svc1? " yes; summary=$STEP
step "re: svc1 \\(UID [0-9]+, group svc1\\) " cancel
leave_users
run_luser
assert_line $summary "Remove the sudo rule $D/luser-svc1"
assert_no_rule svc1
pass
