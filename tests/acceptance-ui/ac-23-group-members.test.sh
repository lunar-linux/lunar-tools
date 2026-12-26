#!/bin/bash
# AC-23: Group members
. "$(dirname "$0")/helpers.sh"
useradd -m -U al
useradd -r svc
groupadd -g 1004 devs
usermod -aG devs alice
groupadd -g 1005 ops
usermod -aG ops bob
save_state
G=" devs (GID 1004) "
C=" Members of devs "

# rows GROUP-MEMBERS...: expected checklist when these (sorted) are members
rows() {
  local m
  for m in "$@"; do echo "$m:on"; done
  awk -F: '{ print ($3 == 0 || ($3 >= 1000 && $3 <= 60000)) ? 0 : 1, $1 }' /etc/passwd | sort -k1,1n -k2,2 \
    | while read -r _ name; do
        case " $* " in *" $name "*) ;; *) echo "$name:off" ;; esac
      done
}
open_devs() { open_group devs; step "$G" pick Members; }
# change TICKS
change() {
  new_run
  open_devs
  step "$C" check "$1"; list=$STEP
  step "*" yes
  step "$G" cancel
  leave_groups
  run_luser
  assert_summarised
}

CASE="group screen and checklist"
new_run
want=$(rows alice)
assert_eq "$(head -n 4 <<<"$want" | tr '\n' ' ')" "alice:on al:off bob:off root:off " "setup"
open_group devs
step "$G" pick Members; screen=$STEP
step "$C" ok; list=$STEP
step "$G" cancel
leave_groups
before=$(snapshot)
run_luser
assert_menu $screen "$G" Members Rename Delete
assert_no_text $screen "Primary group of"
assert_eq "$(checks $list)" "$want" "checklist"
assert_no_cmds
assert_eq "$(snapshot)" "$before" "OK without a change does nothing"

CASE="current members sorted by name"
restore_state; new_run
useradd -M -N zed
useradd -M -N amy
gpasswd -M zed,amy,alice devs >/dev/null   # neither list nor passwd order is sorted
assert_eq "$(gr devs 4)" zed,amy,alice "setup"
want=$(rows alice amy zed)
open_devs
step "$C" cancel; list=$STEP
step "$G" cancel
leave_groups
run_luser
assert_eq "$(checks $list)" "$want" "checklist"

CASE="set exactly the ticked users"
restore_state
change "-alice +al +bob"
assert_eq "$(members devs)" al,bob "members"
assert_eq "$(members ops)" bob "other group untouched"

CASE="system account"
restore_state
change "+svc"
assert_eq "$(members devs)" alice,svc "members"

CASE="none ticked"
restore_state
change "-*"
assert_eq "$(members devs)" "" "members"

for how in cancel esc; do
  CASE="checklist $how"
  restore_state; new_run
  before=$(snapshot)
  open_devs
  step "$C" "$how"
  step "$G" cancel
  leave_groups
  run_luser
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
done

CASE="choices do not carry over"
restore_state; new_run
before=$(snapshot)
want=$(rows bob)
open_devs
step "$C" check "+al"
step "*" no
step "$C" cancel
step "$G" cancel
step "$T_GROUPS" pick ops
step " ops (GID 1005) " pick Members
step " Members of ops " ok; list=$STEP
step " ops (GID 1005) " cancel
leave_groups
run_luser
assert_eq "$(checks $list)" "$want" "checklist of ops"
assert_eq "$(snapshot)" "$before" "nothing changes"

CASE="primary group of"
restore_state; new_run
useradd -m -g devs dave
useradd -m -g devs carol
want=$(rows alice)
open_group devs
step "$G" pick Members; screen=$STEP
step "$C" cancel; list=$STEP
step "$G" cancel
leave_groups
run_luser
assert_text $screen "Primary group of: carol, dave"
assert_eq "$(checks $list)" "$want" "carol and dave are not ticked"
pass
