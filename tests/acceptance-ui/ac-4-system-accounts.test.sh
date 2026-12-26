#!/bin/bash
# AC-4: System accounts
. "$(dirname "$0")/helpers.sh"
cp /etc/login.defs /tmp/login.defs.orig
H="User Full name Groups Login / SSH keys"
all() { cut -d: -f1 /etc/passwd | sort; }

limits() { # limits LINE...: login.defs with only these UID limits
  grep -vE '^[[:space:]]*UID_(MIN|MAX)[[:space:]]' /tmp/login.defs.orig > /etc/login.defs
  [ $# -eq 0 ] || printf '%s\n' "$@" >> /etc/login.defs
}

listed() { # listed NAME...: the default list is exactly these users
  new_run
  go_users; step "$T_USERS" cancel; step "$T_MAIN" cancel
  run_luser
  assert_list 2 "$T_USERS" "$H" "Show system" "$@"
}

useradd -u 999 -r svc999
useradd -u 500 sys500
useradd -u 499 sys499
useradd -u 60000 top
useradd -u 60001 over

CASE="toggle"
go_users
step "$T_USERS" system
step "$T_USERS" system
step "$T_USERS" cancel
step "$T_MAIN" cancel
run_luser
assert_list 2 "$T_USERS" "$H" "Show system" alice bob root top
# shellcheck disable=SC2046
assert_list 3 "$T_USERS" "$H" "Hide system" $(all)
assert_list 4 "$T_USERS" "$H" "Show system" alice bob root top

CASE="Add asks for the kind, and the cursor stays"
new_run
go_users
step "$T_USERS" pick bob
step "$(t_user bob)" cancel
step "$T_USERS" add; step "$T_ADD" cancel
step "$T_USERS" system; before=$STEP
step "$T_USERS" add; at=$STEP
step " Add " cancel; choice=$STEP
step "$T_USERS" add
step " Add " pick User
step "$T_ADD" cancel
step "$T_USERS" system
leave_users; last=$((STEP - 1))
run_luser
assert_cursor $before bob
assert_cursor $at bob
assert_menu $choice " Add " User "System user"
assert_cursor $last bob

CASE="UID_MIN 1000"
limits "UID_MIN 1000" "UID_MAX 60000"
listed alice bob root top

CASE="UID_MIN 500"
limits "UID_MIN 500" "UID_MAX 60000"
listed alice bob root svc999 sys500 top

CASE="UID_MAX 60001"
limits "UID_MIN 1001" "UID_MAX 60001"
listed bob over root top

CASE="values missing"
limits
listed alice bob root top

CASE="file missing"
rm /etc/login.defs
listed alice bob root top
pass
