#!/bin/bash
# AC-18: Shell and other info
. "$(dirname "$0")/helpers.sh"
printf '%s\n' '# /etc/shells: valid login shells' '' /bin/sh /bin/bash /bin/rbash > /etc/shells
usermod -c "Alice Smith,101,555-1,555-2,info" alice
save_state
T=" alice (UID 1000, group alice) "
S=" Shell for alice "
CS=" Custom shell for alice "
O=" Other info for alice "
BAD="These fields can't contain a colon or a comma."

shell() { restore_state; new_run; open_user alice; step "$T" pick Shell; }
end() { step "$T" cancel; screen=$STEP; leave_users; run_luser; }

CASE="list and choose another"
shell
step "$S" pick /bin/sh; list=$STEP
step "*" yes; sum=$STEP
end
assert_summarised
assert_eq "$(tags $list | sort)" "$(printf '%s\n' /bin/bash /bin/rbash /bin/sh '[custom]' | sort)" "shells listed"
if [ "$(dlg $list type)" = radiolist ]; then
  assert_eq "$(ticked $list)" "/bin/bash " "current shell selected"
else
  assert_menu $list "$S" $(tags $list)
  assert_cursor $list /bin/bash
fi
assert_text $sum /bin/sh
assert_eq "$(pw alice 7)" /bin/sh "shell"
assert_row $screen Shell /bin/sh
assert_cursor $screen Shell

CASE="choose the current one"
shell
before=$(snapshot)
step "$S" pick /bin/bash
end
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing changes"

CASE="valid custom shell"
shell
step "$S" pick "[custom]"
step "$CS" type /bin/dash
step "*" yes
end
assert_summarised
assert_eq "$(pw alice 7)" /bin/dash "shell"

for bad in /no/such bash; do
  CASE="custom shell $bad"
  shell
  before=$(snapshot)
  step "$S" pick "[custom]"
  step "$CS" type "$bad"
  step "$T_ERR" ok; err=$STEP
  opt "$CS" cancel
  opt "$S" cancel
  end
  assert_error $err "The shell $bad is not valid."
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
done

# info Field=value...: save the form
info() {
  restore_state; new_run
  open_user alice
  step "$T" pick "Other info"
  fill "$O" "$@"; form=$STEP
  step "*" yes
  end
  assert_summarised
}
gecos() { # the five comma separated parts, however many are stored
  pw alice 5 | awk -F, '{ printf "%s|%s|%s|%s|%s", $1, $2, $3, $4, $5 }'
}

CASE="change all"
info Room=202 "Work phone=555-9" "Home phone=555-8" "Other=new info"
assert_fields $form Room "Work phone" "Home phone" Other
assert_field $form Room 101
assert_field $form "Work phone" 555-1
assert_field $form "Home phone" 555-2
assert_field $form Other info
assert_eq "$(gecos)" "Alice Smith|202|555-9|555-8|new info" "GECOS"
assert_cursor $screen "Other info"

CASE="blank fields are cleared"
info Room= "Home phone="
assert_eq "$(gecos)" "Alice Smith||555-1||info" "GECOS"
info Room= "Work phone=" "Home phone=" Other=
assert_eq "$(gecos)" "Alice Smith||||" "GECOS"

for field in Room "Work phone" "Home phone" Other; do
  for v in a:b a,b; do
    CASE="$field='$v'"
    restore_state; new_run
    before=$(snapshot)
    open_user alice
    step "$T" pick "Other info"
    fill "$O" "$field=$v"
    step "$T_ERR" ok; err=$STEP
    opt "$O" cancel
    close_user alice
    run_luser
    assert_error $err "$BAD"
    assert_no_cmds
    assert_eq "$(snapshot)" "$before" "nothing changes"
  done
done
pass
