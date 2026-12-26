#!/bin/bash
# AC-5: Add a user
. "$(dirname "$0")/helpers.sh"

go_users
step "$T_USERS" add; list=$STEP
fill "$T_ADD" Username=carol "Full name=Carol White" "Home directory=" Shell=/bin/bash \
  Password=Sekret-1 "Repeat password=Sekret-1"; form=$STEP
step " Groups for carol " check "+audio"; groups=$STEP
step " Create user carol? " yes; summary=$STEP
step " carol (UID 1002, group carol) " cancel; screen=$STEP
leave_users
run_luser

assert_eq "$(dlg $list extra-label)" Add "button to add a user"
assert_fields $form Username "Full name" "Home directory" Shell Password "Repeat password"
assert_field $form Username ""
assert_field $form "Full name" ""
assert_field $form "Home directory" ""
assert_field $form Shell /bin/bash
assert_field $form Password ""
assert_field $form "Repeat password" ""
assert_eq "$(ticked $groups)" "" "no group is ticked for a new user"
tags $groups | grep -qx audio || fail "audio missing from the group checklist"
assert_eq "$(dlg $summary yes-label)" Create "accept button of the summary"
assert_eq "$(dlg $summary no-label)" Back "back button of the summary"
assert_line $summary 'useradd -m -U -c Carol\ White -s /bin/bash -G audio carol'
assert_line $summary 'Set the password'
assert_no_secret Sekret-1
assert_eq "$(dlg $screen type)" menu "user screen"

assert_eq "$(pw carol 3)" 1002 "UID"
assert_eq "$(id -gn carol)" carol "primary group"
assert_eq "$(pw carol 6)" /home/carol "home"
assert_eq "$(pw carol 7)" /bin/bash "shell"
assert_eq "$(pw carol 5 | cut -d, -f1)" "Carol White" "full name"
assert_eq "$(supp carol)" audio "supplementary groups"
assert_password carol Sekret-1
assert_eq "$(stat -c %U:%G /home/carol)" carol:carol "owner of the home"
for f in /etc/skel/.bashrc /etc/skel/.profile /etc/skel/.bash_logout; do
  cmp -s "$f" "/home/carol/${f##*/}" || fail "skeleton file ${f##*/} missing or different"
  assert_eq "$(stat -c %U:%G "/home/carol/${f##*/}")" carol:carol "owner of ${f##*/}"
done
pass
