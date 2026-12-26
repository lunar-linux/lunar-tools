#!/bin/bash
# AC-28: Homes used by another account
. "$(dirname "$0")/helpers.sh"
useradd -m -U -s /bin/bash carol
useradd -o -u "$(id -u carol)" -g carol -d /home/carol -M -s /bin/bash carol2
useradd -m -U -s /bin/bash erin
useradd -m -d /home/erin/sub -U -s /bin/bash frank
mkdir -p /srv/data
echo data > /srv/data/file
useradd -r -U -M -d /srv/data -s /usr/sbin/nologin svc
for f in /home/carol/keep.txt /home/erin/keep.txt; do echo keep > "$f"; done
chown carol:carol /home/carol/keep.txt
chown erin:erin /home/erin/keep.txt
assert_eq "$(stat -c %U /srv/data)" root "fixture: owner of /srv/data"
save_state
listing() { find /home /srv /var/mail -printf '%p %y %m %U:%G %s %l\n' | sort; }

# open NAME: open a user's screen, showing system accounts first
open() {
  restore_state; new_run
  T=$(t_user "$1")
  go_users
  step "$T_USERS" pick "[system]"
  step "$T_USERS" pick "$1"
}
leave() { step "$T" cancel; leave_users; run_luser; }

# home of each account, and the line its Delete menu must show
for spec in \
  "carol2|/home/carol|/home/carol can't be deleted, carol uses it too." \
  "erin|/home/erin|/home/erin can't be deleted, frank uses it too." \
  "svc|/srv/data|"; do
  IFS='|' read -r u home why <<<"$spec"

  CASE="delete menu of $u"
  open "$u"
  step "$T" pick Delete
  step " Delete $u " cancel; menu=$STEP
  leave
  assert_menu "$menu" " Delete $u " "Keep home"
  assert_row "$menu" "Keep home" "Keep $home"
  assert_text "$menu" "Other files owned by $u are kept."
  [ -z "$why" ] || assert_text "$menu" "$why"
  assert_no_cmds

  CASE="delete $u"
  open "$u"
  files=$(listing)
  step "$T" pick Delete
  step " Delete $u " pick "Keep home"
  step " Delete user $u? " yes
  step "$T_USERS" cancel
  step "$T_MAIN" cancel
  run_luser
  assert_summarised
  assert_cmds "userdel $u"
  assert_no_user "$u"
  assert_eq "$(listing)" "$files" "no file touched"

  CASE="change the home of $u to a missing path"
  open "$u"
  files=$(listing)
  step "$T" pick Details
  fill " Details for $u " "Home directory=/srv/moved"
  step " Change $u? " yes   # a " Move the files? " question would fail here
  leave
  assert_summarised
  assert_eq "$(wc -l < "$DLG/cmds")" 1 "one command"
  assert_eq "$(pw "$u" 6)" /srv/moved "home setting"
  [ ! -e /srv/moved ] || fail "/srv/moved was created"
  assert_eq "$(listing)" "$files" "only the setting changes"
done
pass
