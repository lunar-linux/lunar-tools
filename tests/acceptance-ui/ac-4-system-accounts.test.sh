#!/bin/bash
# AC-4: System accounts
. "$(dirname "$0")/helpers.sh"
cp /etc/login.defs /tmp/login.defs.orig
all() { cut -d: -f1 /etc/passwd | sort; }

limits() { # limits LINE...: login.defs with only these UID limits
  grep -vE '^[[:space:]]*UID_(MIN|MAX)[[:space:]]' /tmp/login.defs.orig > /etc/login.defs
  [ $# -eq 0 ] || printf '%s\n' "$@" >> /etc/login.defs
}

listed() { # listed NAME...: the default list is exactly these users
  new_run
  go_users; step "$T_USERS" cancel; step "$T_MAIN" cancel
  run_luser
  assert_menu 2 "$T_USERS" "[new]" "$@" "[system]"
}

useradd -u 999 -r svc999
useradd -u 500 sys500
useradd -u 499 sys499
useradd -u 60000 top
useradd -u 60001 over

CASE="toggle"
go_users
step "$T_USERS" pick "[system]"
step "$T_USERS" pick "[system]"
step "$T_USERS" cancel
step "$T_MAIN" cancel
run_luser
assert_menu 2 "$T_USERS" "[new]" alice bob root top "[system]"
assert_row 2 "[system]" "Show system accounts"
# shellcheck disable=SC2046
assert_menu 3 "$T_USERS" "[new]" "[new system]" $(all) "[system]"
assert_row 3 "[new system]" "Add a system user"
assert_row 3 "[system]" "Hide system accounts"
assert_menu 4 "$T_USERS" "[new]" alice bob root top "[system]"
assert_row 4 "[system]" "Show system accounts"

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
