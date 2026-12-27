#!/bin/bash
# AC-9: Add a system user
. "$(dirname "$0")/helpers.sh"

# add NAME HOME: sets $form and $summary
add() {
  new_run
  go_users
  step "$T_USERS" system
  step "$T_USERS" add; step " Add " pick "System user"
  fill "$T_ADDSYS" "Username=$1" "Full name=Service $1" "Home directory=$2"; form=$STEP
  opt " Groups for $1 " ok
  step "*" yes; summary=$STEP
  opt "re: $1 \\(UID [0-9]+, group $1\\) " cancel
  leave_users
  run_luser
  assert_summarised
}

check_new() { # check_new NAME
  local uid
  uid=$(pw "$1" 3)
  [ -n "$uid" ] || fail "$1 was not created"
  [ "$uid" -lt 1000 ] || fail "UID $uid of $1 is not below UID_MIN"
  assert_eq "$(id -gn "$1")" "$1" "own group"
  cmds | grep -E '^useradd ' | grep -E ' -r( |$)' | grep -qE ' -U( |$)' || fail "useradd -r -U was not run"
}

CASE="blank home"
add svc1 ""
assert_fields $form Username "Full name" "Home directory" Shell
assert_eq "$(dlg $form ok-label)" OK "OK button of the form"
assert_field $form Username ""
assert_field $form "Full name" ""
assert_field $form "Home directory" ""
assert_field $form Shell /usr/sbin/nologin
check_new svc1
assert_eq "$(pw svc1 7)" /usr/sbin/nologin "shell"
assert_eq "$(pw svc1 5 | cut -d, -f1)" "Service svc1" "full name"
h=$(pw svc1 6)
[ ! -e "$h" ] || [ "$h" = /nonexistent ] || [ "$h" = / ] || fail "a home directory was created: $h"
[ ! -e /home/svc1 ] || fail "/home/svc1 was created"

CASE="given home"
add svc2 /srv/svc2
check_new svc2
assert_contains "$(cmds | grep '^useradd ')" " -d /srv/svc2 -m " "useradd options"
assert_text $summary " -d /srv/svc2 -m "
assert_eq "$(pw svc2 6)" /srv/svc2 "home"
assert_eq "$(stat -c '%F %U' /srv/svc2)" "directory svc2" "home created"

# shell_filled PATH: the shell filled into the system user form
shell_filled() {
  new_run
  go_users
  step "$T_USERS" system
  step "$T_USERS" add; step " Add " pick "System user"
  step "$T_ADDSYS" cancel; form=$STEP
  leave_users
  run_luser
  assert_field $form Shell "$1"
}

# /sbin is a link to /usr/sbin here; make it a directory of its own so that
# /sbin/nologin can exist without /usr/sbin/nologin.
CASE="only /sbin/nologin and /bin/false"
mv /sbin /tmp/sbin-link
mkdir /sbin
ln -s /usr/sbin/* /sbin/
mv /sbin/nologin /tmp/nologin-link
cp /usr/sbin/nologin /sbin/nologin
mv /usr/sbin/nologin /tmp/nologin-binary
[ -x /sbin/nologin ] && [ ! -e /usr/sbin/nologin ] || fail "setup"
shell_filled /sbin/nologin

CASE="only /bin/false left"
mv /sbin/nologin /tmp/nologin-sbin
[ ! -e /sbin/nologin ] && [ ! -e /usr/sbin/nologin ] || fail "setup"
shell_filled /bin/false
pass
