#!/bin/bash
# AC-6: Blank fields when adding
. "$(dirname "$0")/helpers.sh"
save_state
FULL=(Username=carol "Full name=Carol White" "Home directory=" Shell=/bin/bash
      Password=Sekret-1 "Repeat password=Sekret-1")

# rejected CASE MESSAGE Field=value...
rejected() {
  CASE=$1
  local msg=$2 err
  shift 2
  restore_state; new_run
  local before
  before=$(snapshot)
  go_users
  step "$T_USERS" pick "[new]"
  fill "$T_ADD" "${FULL[@]}" "$@"
  step "$T_ERR" ok; err=$STEP
  step "$T_ADD" cancel
  leave_users
  run_luser
  assert_error $err "$msg"
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing may be created"
}

# created CASE TICK Field=value...   sets $summary
created() {
  CASE=$1
  local tick=$2
  shift 2
  restore_state; new_run
  go_users
  step "$T_USERS" pick "[new]"
  fill "$T_ADD" "${FULL[@]}" "$@"
  step " Groups for carol " check "$tick"
  step " Create user carol? " yes; summary=$STEP
  step " carol (UID 1002, group carol) " cancel
  leave_users
  run_luser
  assert_eq "$(id -gn carol)" carol "primary group"
}

rejected "username blank" "The username can't be empty." Username=
rejected "shell blank" "The shell can't be empty." Shell=

created "full name blank" "+audio" "Full name="
assert_eq "$(pw carol 5 | tr -d ,)" "" "no full name"

created "home blank" "+audio" "Home directory="
assert_eq "$(pw carol 6)" /home/carol "home"
[ -d /home/carol ] || fail "/home/carol not created"
assert_line $summary 'useradd -m -U -c Carol\ White -s /bin/bash -G audio carol'

created "both passwords blank" "+audio" Password= "Repeat password="
assert_line $summary 'Password: none, only SSH keys can log in'
assert_no_text $summary 'Set the password'
case "$(sh_ carol 2)" in
  '!'*|'*'*) ;;
  *) fail "carol has a usable password field: '$(sh_ carol 2)'" ;;
esac
assert_eq "$(sh_ carol 8)" "" "the account is not expired"
assert_eq "$(cmds | grep -cE '^(chpasswd|passwd)')" 0 "no password command"

created "no group ticked" "-*"
assert_line $summary 'useradd -m -U -c Carol\ White -s /bin/bash carol'
assert_no_text $summary ' -G '
assert_eq "$(supp carol)" "" "only the primary group"
pass
