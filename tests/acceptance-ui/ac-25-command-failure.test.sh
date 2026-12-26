#!/bin/bash
# AC-25: When a command fails
. "$(dirname "$0")/helpers.sh"
save_state
T=" alice (UID 1000, group alice) "
ANY_ALICE="re: (alice|alicia) \\(UID 1000, group (alice|alicia)\\) "

# fail_nth N: the Nth account changing command of the next run fails
fail_nth() { echo "$1" > "$DLG/fail_at"; }
nth() { sed -n "$1p" "$DLG/cmds"; }
check_error() { # check_error STEP N: command N failed, 1..N-1 succeeded
  local text failed i
  assert_summarised
  assert_eq "$(dlg "$1" type)" msgbox "error dialog"
  assert_eq "$(dlg "$1" title)" "$T_ERR" "error title"
  text=$(dlg "$1" norm)
  assert_eq "$(wc -l < "$DLG/cmds")" "$2" "no command runs after the failed one"
  failed=$(nth "$2")
  assert_contains "$text" "simulated failure of ${failed%% *}" "output of the failed command"
  if [ "$2" -eq 1 ]; then
    assert_contains "$text" "Nothing was changed." "nothing done"
    assert_lacks "$text" "Already done:" "nothing done"
  else
    assert_contains "$text" "Already done:" "completed commands"
    assert_lacks "$text" "Nothing was changed." "something was done"
    for ((i = 1; i < $2; i++)); do
      assert_contains "${text#*Already done:}" "$(nth $i)" "completed command $i"
    done
  fi
}

rename() { # rename alice to alicia with command N failing
  restore_state; new_run; fail_nth "$1"
  open_user alice
  step "$T" pick Details
  fill " Details for alice " Username=alicia
  step " Change alice? " yes
  step "$T_ERR" ok; err=$STEP
  step "$ANY_ALICE" cancel; screen=$STEP
  leave_users
  run_luser
  check_error $err "$1"
  local name=alice group=alice
  ! getent passwd alicia >/dev/null || name=alicia
  ! getent group alicia >/dev/null || group=alicia
  assert_eq "$(dlg $screen title)" " $name (UID 1000, group $group) " "screen shows current values"
  assert_contains "$(dlg $err norm)" "$(nth "$1")" "failed command"
}

CASE="rename, first command fails"
rename 1
assert_eq "$(pw alice 3)" 1000 "user unchanged"
assert_eq "$(gr alice 3)" 1000 "group unchanged"

CASE="rename, second command fails"
rename 2
n=0
! getent passwd alicia >/dev/null || n=$((n + 1))
! getent group alicia >/dev/null || n=$((n + 1))
assert_eq "$n" 1 "the first change is not undone"

add_carol() { # add carol with command N failing
  restore_state; new_run; fail_nth "$1"
  go_users
  step "$T_USERS" pick "[new]"
  fill "$T_ADD" Username=carol "Full name=Carol" Password=Sekret-1 "Repeat password=Sekret-1"
  step " Groups for carol " ok
  step " Create user carol? " yes
  step "$T_ERR" ok; err=$STEP
}

CASE="add user, useradd fails"
add_carol 1
step "$T_USERS" cancel
step "$T_MAIN" cancel
run_luser
check_error $err 1
assert_contains "$(dlg $err norm)" "$(nth 1)" "failed command"
assert_contains "$(nth 1)" "useradd " "first command"
assert_no_user carol
assert_no_secret Sekret-1

CASE="add user, only the password fails"
add_carol 2
step " carol (UID 1002, group carol) " cancel; screen=$STEP
leave_users
run_luser
check_error $err 2
assert_eq "$(pw carol 3)" 1002 "the user stays"
assert_row $screen Password none
case "$(dlg $err norm)" in
  *"Set the password"*|*"$(nth 2)"*) ;;
  *) fail "the failed command is not shown: $(dlg $err norm)" ;;
esac
assert_no_secret Sekret-1

CASE="add group fails"
restore_state; new_run; fail_nth 1
go_groups
step "$T_GROUPS" pick "[new]"
step "$T_ADDGRP" type ops
step " Create group ops? " yes
step "$T_ERR" ok; err=$STEP
step "$T_GROUPS" cancel
step "$T_MAIN" cancel
run_luser
check_error $err 1
assert_contains "$(dlg $err norm)" "$(nth 1)" "failed command"
assert_no_group ops

CASE="shell change fails"
restore_state; new_run; fail_nth 1
open_user alice
step "$T" pick Shell
step " Shell for alice " pick /bin/sh
step "*" yes
step "$T_ERR" ok; err=$STEP
step "$T" cancel; screen=$STEP
leave_users
run_luser
check_error $err 1
assert_contains "$(dlg $err norm)" "$(nth 1)" "failed command"
assert_row $screen Shell /bin/bash

CASE="success shows no result box"
restore_state; new_run
touch "$DLG/chatty"
open_user alice
step "$T" pick Details
fill " Details for alice " Username=alicia
step " Change alice? " yes
step " alicia (UID 1000, group alicia) " cancel
leave_users
run_luser
assert_summarised
assert_eq "$(pw alicia 3)" 1000 "renamed"
pass
