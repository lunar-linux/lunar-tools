#!/bin/bash
# AC-40: The settings of a new user
. "$(dirname "$0")/helpers.sh"
save_state
N=" New user carol "
PW=(Password=Sekret-1 "Repeat password=Sekret-1")
begin() { restore_state; new_run; go_users; step "$T_USERS" add; }

CASE="no home directory"
begin
fill "$T_ADD" Username=carol "${PW[@]}"
step "$N" pick "Home directory"
step "$N" create; settings=$STEP
step " Create user carol? " yes; summary=$STEP
step " carol (UID 1002, group carol) " cancel
leave_users
run_luser
assert_row $settings "Home directory" "don't create"
assert_line $summary 'useradd -M -U -s /bin/bash carol'
assert_text $summary "SSH keys won't work without a home directory."
assert_summarised
assert_eq "$(pw carol 6)" /home/carol "home in the account"
[ ! -e /home/carol ] || fail "/home/carol was created"

CASE="no home directory and no password"
begin
fill "$T_ADD" Username=carol
step "$N" pick "Home directory"
step "$N" create
step " Create user carol? " yes; summary=$STEP
step " carol (UID 1002, group carol) " cancel
leave_users
run_luser
assert_line $summary "Password: none, and no home directory for SSH keys. The user can't log in."
assert_no_text $summary "only SSH keys"

CASE="switched off and on again"
begin
fill "$T_ADD" Username=carol "${PW[@]}"
step "$N" pick "Home directory"
step "$N" pick "Home directory"
step "$N" pick "Default group"
step "$N" pick "Default group"
step "$N" create; settings=$STEP
step " Create user carol? " yes; summary=$STEP
step " carol (UID 1002, group carol) " cancel
leave_users
run_luser
assert_row $settings "Home directory" "create /home/carol"
assert_row $settings "Default group" "create carol"
assert_line $summary 'useradd -m -U -s /bin/bash carol'

CASE="no default group"
begin
fill "$T_ADD" Username=carol "${PW[@]}"
new_groups carol "+audio +users"
step "$N" pick "Default group"
step "$N" pick "Additional groups"; settings=$STEP
step " Groups for carol " cancel; groups=$STEP
step "$N" create
step " Create user carol? " yes; summary=$STEP
step " carol (UID 1002, group users) " cancel
leave_users
run_luser
assert_row $settings "Default group" "don't create, use users"
assert_row $settings "Additional groups" audio
! tags $groups | grep -qx users || fail "the primary group is in the checklist"
assert_line $summary 'useradd -m -g users -s /bin/bash -G audio carol'
assert_no_group carol
assert_eq "$(id -gn carol)" users "primary group"
assert_eq "$(supp carol)" audio "supplementary groups"

CASE="a group with that name exists"
begin
fill "$T_ADD" Username=audio "${PW[@]}"
step " New user audio " pick "Default group"; settings=$STEP
step "$T_ERR" ok; err=$STEP
step " New user audio " create
step " Create user audio? " yes; summary=$STEP
step " audio (UID 1002, group users) " cancel
leave_users
run_luser
assert_row $settings "Default group" "use users, a group named audio already exists"
assert_error $err "A group named audio already exists."
assert_line $summary 'useradd -m -g users -s /bin/bash audio'
assert_eq "$(id -gn audio)" users "primary group"

CASE="settings survive a new username"
begin
fill "$T_ADD" Username=audio "${PW[@]}"
step " New user audio " pick "Home directory"
step " New user audio " cancel
fill "$T_ADD" Username=carol "${PW[@]}"
step "$N" cancel; settings=$STEP
step "$T_ADD" cancel
leave_users
run_luser
assert_row $settings "Home directory" "don't create"
assert_row $settings "Default group" "create carol"
assert_no_cmds

CASE="another place for homes"
begin
cp /etc/default/useradd /tmp/useradd.orig
sed -i '/^#* *HOME=/d' /etc/default/useradd
echo HOME=/srv/homes >> /etc/default/useradd
mkdir -p /srv/homes
fill "$T_ADD" Username=carol "${PW[@]}"
step "$N" create; settings=$STEP
step " Create user carol? " yes
step " carol (UID 1002, group carol) " cancel
leave_users
run_luser
cp /tmp/useradd.orig /etc/default/useradd
assert_row $settings "Home directory" "create /srv/homes/carol"
assert_eq "$(pw carol 6)" /srv/homes/carol "home"
pass
