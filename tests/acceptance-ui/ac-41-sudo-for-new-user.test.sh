#!/bin/bash
# AC-41: Sudo for a new user
. "$(dirname "$0")/helpers.sh"
. "$(dirname "$0")/helpers-sudo.sh"
save_state
N=" New user carol "
S=" carol (UID 1002, group carol) "
PW=(Password=Sekret-1 "Repeat password=Sekret-1")
start() { begin; go_users; step "$T_USERS" add; }

CASE="with a password"
start
fill "$T_ADD" Username=carol "${PW[@]}"
step "$N" pick Sudo
step "$N" create; settings=$STEP
step " Create user carol? " yes; summary=$STEP
step "$S" cancel; screen=$STEP
leave_users
run_luser
assert_row $settings Sudo "yes, with password"
assert_line $summary "Allow sudo with $D/luser-carol"
assert_no_text $summary "Sudo won't work"
assert_row $screen Sudo "yes, with password"
assert_rule carol
assert_contains "$(sudo -l -U carol)" "(ALL : ALL) ALL" "all commands"
assert_lacks "$(sudo -l -U carol)" NOPASSWD "a password is asked for"
assert_eq "$(sudo_can alice)" no "nobody else gets sudo"

CASE="without a password"
start
fill "$T_ADD" Username=carol
step "$N" pick Sudo
step "$N" create
step " Create user carol? " yes; summary=$STEP
step "$S" cancel
leave_users
run_luser
assert_line $summary "Sudo won't work until the user has a password."
assert_rule carol

CASE="not chosen"
start
fill "$T_ADD" Username=carol "${PW[@]}"
step "$N" create
step " Create user carol? " yes; summary=$STEP
step "$S" cancel; screen=$STEP
leave_users
run_luser
assert_no_text $summary "udo"
assert_row $screen Sudo no
assert_no_rule carol

CASE="a rule is left from an earlier carol"
start
rule_of carol > $D/luser-carol
fill "$T_ADD" Username=carol "${PW[@]}"
step "$N" create
step " Create user carol? " yes; summary=$STEP
step "$S" cancel; screen=$STEP
leave_users
run_luser
assert_line $summary "Remove the sudo rule $D/luser-carol"
assert_row $screen Sudo no
assert_no_rule carol

CASE="useradd fails"
start
echo 1 > "$DLG/fail_at"
fill "$T_ADD" Username=carol "${PW[@]}"
step "$N" pick Sudo
step "$N" create
step " Create user carol? " yes
step "$T_ERR" ok
leave_users
run_luser
[ ! -e $D/luser-carol ] || fail "a rule for a user that was not created"

CASE="sudoers does not read the directory"
start
cp /etc/sudoers /tmp/sudoers.orig
sed -i '/includedir/d' /etc/sudoers
fill "$T_ADD" Username=carol "${PW[@]}"
step "$N" pick Sudo
step "$N" create
step " Create user carol? " yes
step "$T_ERR" ok; err=$STEP
step "$S" cancel; screen=$STEP
leave_users
run_luser
assert_text $err "Sudo does not use the new rule."
assert_row $screen Sudo no
assert_no_rule carol
cat /tmp/sudoers.orig > /etc/sudoers

CASE="sudo is not installed"
start
hide_sudo
fill "$T_ADD" Username=carol "${PW[@]}"
step "$N" pick Sudo; settings=$STEP
step "$T_ERR" ok; err=$STEP
step "$N" create; again=$STEP
step " Create user carol? " yes; summary=$STEP
step "$S" pick Sudo; screen=$STEP
step "$T_ERR" ok; err2=$STEP
step "$S" cancel
leave_users
run_luser
assert_row $settings Sudo "not available, sudo is not installed"
assert_row $again Sudo "not available, sudo is not installed"
assert_row $screen Sudo "not available, sudo is not installed"
assert_error $err "Sudo is not installed."
assert_error $err2 "Sudo is not installed."
assert_no_text $summary "udo"
[ ! -e $D/luser-carol ] || fail "a rule was written"
pass
