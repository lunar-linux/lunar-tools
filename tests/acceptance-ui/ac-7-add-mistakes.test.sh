#!/bin/bash
# AC-7: Mistakes in the add form
. "$(dirname "$0")/helpers.sh"
save_state
BAD_NAME="Not a valid username. Use at most 32 lowercase letters, digits, - and _, starting with a letter or _."
BAD_HOME="The home directory must be a full path starting with / and can't contain a colon."
BAD_FULL="The full name can't contain a colon or a comma."
MISMATCH="Passwords did not match, please enter again."
N32=abcdefghijklmnopqrstuvwxyz012345
N33=${N32}6
assert_eq "${#N32} ${#N33}" "32 33" "setup"

# mistake MESSAGE USERNAME FULLNAME HOME SHELL PASSWORD REPEAT
mistake() {
  local msg=$1 u=$2 f=$3 h=$4 s=$5 err again before
  CASE="$u|$f|$h|$s|$6|$7"
  restore_state; new_run
  before=$(snapshot)
  go_users
  step "$T_USERS" pick "[new]"
  fill "$T_ADD" "Username=$u" "Full name=$f" "Home directory=$h" "Shell=$s" \
    "Password=$6" "Repeat password=$7"
  step "$T_ERR" ok; err=$STEP
  step "$T_ADD" cancel; again=$STEP
  leave_users
  run_luser
  assert_error $err "$msg"
  assert_field $again Username "$u"
  assert_field $again "Full name" "$f"
  assert_field $again "Home directory" "$h"
  assert_field $again Shell "$s"
  assert_field $again Password ""
  assert_field $again "Repeat password" ""
  assert_no_secret Sekret-1
  assert_no_cmds
  assert_eq "$(snapshot)" "$before" "nothing may be created"
}

# accepted USERNAME FULLNAME
accepted() {
  local u=$1 f=$2
  CASE="accepted $u|$f"
  restore_state; new_run
  go_users
  step "$T_USERS" pick "[new]"
  fill "$T_ADD" "Username=$u" "Full name=$f" Password=Sekret-1 "Repeat password=Sekret-1"
  step " Groups for $u " ok
  step " Create user $u? " yes
  step " $u (UID 1002, group $u) " cancel
  leave_users
  run_luser
  assert_eq "$(pw "$u" 3)" 1002 "user created"
  assert_eq "$(pw "$u" 5 | cut -d, -f1)" "$f" "full name stored as typed"
}

ok=(Sekret-1 Sekret-1)
for u in Bad 1abc "a b" -x "$N33"; do
  mistake "$BAD_NAME" "$u" "Carol White" "" /bin/bash "${ok[@]}"
done
accepted _a-1 "Carol White"
accepted "$N32" "Carol White"
mistake "User alice already exists." alice "Carol White" "" /bin/bash "${ok[@]}"
mistake "A group named audio already exists." audio "Carol White" "" /bin/bash "${ok[@]}"
mistake "$BAD_FULL" carol "a:b" "" /bin/bash "${ok[@]}"
mistake "$BAD_FULL" carol "a,b" "" /bin/bash "${ok[@]}"
accepted carol 'Bob "B" $(id)'
mistake "$BAD_HOME" carol "Carol White" srv/x /bin/bash "${ok[@]}"
mistake "$BAD_HOME" carol "Carol White" /a:b /bin/bash "${ok[@]}"
mistake "The shell /no/such is not valid." carol "Carol White" "" /no/such "${ok[@]}"
mistake "The shell bash is not valid." carol "Carol White" "" bash "${ok[@]}"
mistake "$MISMATCH" carol "Carol White" /srv/x /bin/bash Sekret-1 Sekret-2
mistake "$MISMATCH" carol "Carol White" "" /bin/bash Sekret-1 ""

# several mistakes: only the first, in field order
mistake "$BAD_NAME" Bad "a:b" srv/x bash Sekret-1 Sekret-2
mistake "$BAD_FULL" carol "a:b" srv/x bash Sekret-1 Sekret-2
mistake "$BAD_HOME" carol "Carol White" srv/x bash Sekret-1 Sekret-2
mistake "The shell bash is not valid." carol "Carol White" /srv/x bash Sekret-1 Sekret-2
pass
