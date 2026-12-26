#!/bin/bash
# AC-12: Changing the home directory
. "$(dirname "$0")/helpers.sh"
echo data > /home/alice/keep.txt
chown alice:alice /home/alice/keep.txt
save_state
T=" alice (UID 1000, group alice) "
F=" Details for alice "
Q=" Move the files? "
listing() { find "$@" -printf '%p %y %m %u:%g %s\n' | sort; }

start() { # start PATH
  open_user alice
  step "$T" pick Details
  fill "$F" "Home directory=$1"
}
accept() { # summary, then back out
  step " Change alice? " yes; summary=$STEP
  close_user alice
}

CASE="missing, Yes"
restore_state; new_run
start /srv/alice
step "$Q" yes
accept
run_luser
assert_summarised
assert_text $summary /srv/alice
assert_eq "$(pw alice 6)" /srv/alice "home setting"
[ ! -e /home/alice ] || fail "/home/alice still exists"
assert_eq "$(cat /srv/alice/keep.txt)" data "file moved"
assert_eq "$(stat -c %U /srv/alice /srv/alice/keep.txt | tr '\n' ' ')" "alice alice " "owner"

CASE="missing, No"
restore_state; new_run
files=$(listing /home/alice)
start /srv/alice
step "$Q" no
accept
run_luser
assert_summarised
assert_eq "$(pw alice 6)" /srv/alice "home setting"
assert_eq "$(listing /home/alice)" "$files" "files stay"
[ ! -e /srv/alice ] || fail "/srv/alice was created"

CASE="missing, Esc"
restore_state; new_run
before=$(snapshot)
start /srv/alice
step "$Q" esc
step "$F" cancel
close_user alice
run_luser
assert_no_cmds
assert_eq "$(snapshot)" "$before" "nothing changes"

CASE="new path exists"
restore_state; new_run
mkdir /srv/old
echo other > /srv/old/other
files=$(listing /home/alice /srv/old)
start /srv/old
accept
run_luser
assert_summarised
assert_eq "$(pw alice 6)" /srv/old "home setting"
assert_eq "$(listing /home/alice /srv/old)" "$files" "both directories untouched"

for new in /srv/alice /srv/old; do
  CASE="old home missing, new $new"
  restore_state; new_run
  rm -rf /home/alice
  [ "$new" != /srv/old ] || mkdir /srv/old
  start "$new"
  accept
  run_luser
  assert_summarised
  assert_eq "$(pw alice 6)" "$new" "home setting"
  [ ! -e /home/alice ] || fail "/home/alice was created"
done
pass
