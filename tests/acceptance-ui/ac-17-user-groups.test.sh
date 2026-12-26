#!/bin/bash
# AC-17: A user's groups
. "$(dirname "$0")/helpers.sh"
groupadd -r wheel
usermod -G audio alice
save_state
T=" alice (UID 1000, group alice) "
C=" Groups for alice "

# expected NAME: checklist rows for this user
expected() {
  local own cur
  own=$(id -gn "$1")
  cur=$(supp "$1" | tr ',' '\n' | sed '/^$/d')
  [ -z "$cur" ] || sed 's/$/:on/' <<<"$cur"
  cut -d: -f1 /etc/group | grep -vxF -e "$own" ${cur:+-e "$cur"} | sort | sed 's/$/:off/'
}
# change TICKS: open alice's groups, apply, accept the summary
change() {
  new_run
  open_user alice
  step "$T" pick Groups
  step "$C" check "$1"; list=$STEP
  step "*" yes; sum=$STEP
  step "$T" cancel; screen=$STEP
  leave_users
  run_luser
  assert_summarised
}

CASE="tick wheel"
want=$(expected alice)
change "+wheel"
assert_eq "$(checks $list)" "$want" "checklist"
assert_eq "$(supp alice)" audio,wheel "groups"
assert_eq "$(pw alice 4)" 1000 "primary group"
assert_row $screen Groups "audio, wheel"
assert_cursor $screen Groups

CASE="untick all"
change "-*"
assert_eq "$(supp alice)" "" "only the primary group is left"
assert_eq "$(pw alice 4)" 1000 "primary group"
assert_row $screen Groups none

for how in ok cancel esc; do
  CASE="no change: $how"
  restore_state; new_run
  before=$(snapshot)
  open_user alice
  step "$T" pick Groups
  if [ $how = ok ]; then step "$C" ok; else step "$C" "$how"; fi
  close_user alice
  run_luser
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
done

CASE="current groups sorted by name"
restore_state; new_run
for g in zulu mike bravo; do groupadd "$g"; done
usermod -G zulu,bravo,audio alice   # /etc/group order: audio, zulu, bravo
want=$(expected alice)
assert_eq "$(head -n 3 <<<"$want" | tr '\n' ' ')" "audio:on bravo:on zulu:on " "setup"
open_user alice
step "$T" pick Groups
step "$C" cancel; list=$STEP
close_user alice
run_luser
assert_eq "$(checks $list)" "$want" "checklist"

CASE="choices do not carry over"
restore_state; new_run
usermod -G users bob
before=$(snapshot)
want=$(expected bob)
open_user alice
step "$T" pick Groups
step "$C" check "+wheel -audio"
step "*" no
step "$C" cancel
step "$T" cancel
step "$T_USERS" pick bob
step " bob (UID 1001, group bob) " pick Groups
step " Groups for bob " ok; list=$STEP
step " bob (UID 1001, group bob) " cancel
leave_users
run_luser
assert_eq "$(checks $list)" "$want" "bob's checklist"
assert_eq "$(snapshot)" "$before" "nothing changes"
pass
