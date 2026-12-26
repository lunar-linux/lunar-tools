#!/bin/bash
# AC-34: Shells outside /etc/shells
. "$(dirname "$0")/helpers.sh"
printf '%s\n' /bin/sh /bin/bash > /etc/shells
mkdir -p /opt/mydir
printf '#!/bin/sh\nexec /bin/sh "$@"\n' > /opt/mysh
cp /opt/mysh /opt/noexec
cp /opt/mysh /opt/my:sh
chmod 755 /opt/mysh /opt/my:sh
chmod 644 /opt/noexec
save_state
T=" alice (UID 1000, group alice) "
S=" Shell for alice "
CS=" Custom shell for alice "
BAD=(/opt/mydir /opt/noexec /opt/my:sh)

CASE="custom shell /opt/mysh"
new_run
open_user alice
step "$T" pick Shell
step "$S" pick "[custom]"
step "$CS" type /opt/mysh
step "*" yes; sum=$STEP
step "$T" cancel; screen=$STEP
leave_users
run_luser
assert_summarised
assert_eq "$(pw alice 7)" /opt/mysh "shell"
assert_row $screen Shell /opt/mysh

for bad in "${BAD[@]}"; do
  CASE="custom shell $bad"
  restore_state; new_run
  before=$(snapshot)
  open_user alice
  step "$T" pick Shell
  step "$S" pick "[custom]"
  step "$CS" type "$bad"
  step "$T_ERR" ok; err=$STEP
  opt "$CS" cancel
  opt "$S" cancel
  close_user alice
  run_luser
  assert_error $err "The shell $bad is not valid."
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
done

CASE="add a user with /opt/mysh"
restore_state; new_run
go_users
step "$T_USERS" pick "[new]"
fill "$T_ADD" Username=carol Shell=/opt/mysh
step " Groups for carol " ok
step " Create user carol? " yes
step " carol (UID 1002, group carol) " cancel
leave_users
run_luser
assert_summarised
assert_eq "$(pw carol 7)" /opt/mysh "shell of carol"

for bad in "${BAD[@]}"; do
  CASE="add a user with $bad"
  restore_state; new_run
  before=$(snapshot)
  go_users
  step "$T_USERS" pick "[new]"
  fill "$T_ADD" Username=carol "Shell=$bad"
  step "$T_ERR" ok; err=$STEP
  step "$T_ADD" cancel
  leave_users
  run_luser
  assert_error $err "The shell $bad is not valid."
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing changes"
done

CASE="current shell is outside /etc/shells"
restore_state; new_run
usermod -s /opt/mysh alice
before=$(snapshot)
open_user alice
step "$T" pick Shell
step "$S" pick "[custom]"; list=$STEP
step "$CS" cancel; box=$STEP
opt "$S" cancel
close_user alice
run_luser
assert_cursor $list "[custom]"
assert_eq "$(dlg $box init)" /opt/mysh "custom input is filled in"
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing changes"
pass
