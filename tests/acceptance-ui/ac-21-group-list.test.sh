#!/bin/bash
# AC-21: Group list
. "$(dirname "$0")/helpers.sh"
groupadd -g 1004 devs
usermod -aG devs alice
usermod -aG devs bob
groupadd -g 900 wheel
cp /etc/login.defs /tmp/login.defs.orig
H="Group Members"
all() { cut -d: -f1 /etc/group | sort; }

limits() {
  grep -vE '^[[:space:]]*GID_(MIN|MAX)[[:space:]]' /tmp/login.defs.orig > /etc/login.defs
  [ $# -eq 0 ] || printf '%s\n' "$@" >> /etc/login.defs
}
listed() { # listed NAME...: the default list
  new_run
  go_groups; step "$T_GROUPS" cancel; step "$T_MAIN" cancel
  run_luser
  assert_list 2 "$T_GROUPS" "$H" "Show system" "$@"
}

CASE="list and toggle"
go_groups
step "$T_GROUPS" system
step "$T_GROUPS" system
step "$T_GROUPS" cancel
step "$T_MAIN" cancel
run_luser
assert_list 2 "$T_GROUPS" "$H" "Show system" alice bob devs
assert_row 2 alice "-"
assert_row 2 devs "alice,bob"
# shellcheck disable=SC2046
assert_list 3 "$T_GROUPS" "$H" "Hide system" $(all)
assert_list 4 "$T_GROUPS" "$H" "Show system" alice bob devs

CASE="Back in the form for a group returns to the list"
new_run
go_groups
step "$T_GROUPS" system
step "$T_GROUPS" add
step " Add " pick Group; choice=$STEP
step "$T_ADDGRP" cancel
leave_groups
run_luser
assert_menu $choice " Add " Group "System group"

CASE="no groups to list"
limits "GID_MIN 50000" "GID_MAX 60000"
new_run
go_groups
step "$T_GROUPS" pick "(none)"
step "$T_GROUPS" add; step "$T_ADDGRP" cancel
leave_groups
run_luser
assert_list 2 "$T_GROUPS" "$H" "Show system" "(none)"
limits "GID_MIN 1000" "GID_MAX 60000"

CASE="members cut to 40"
names=()
for n in memberaaaa memberbbbb membercccc memberdddd; do
  useradd -M -N "$n"
  names+=("$n")
done
groupadd -g 1200 many
gpasswd -M "$(IFS=,; echo "${names[*]}")" many >/dev/null
full=$(IFS=,; echo "${names[*]}")
assert_eq "${#full}" 43 "setup"
listed alice bob devs many
assert_row 2 many "${full:0:40}"

CASE="range"
groupadd -g 999 g999
groupadd -g 500 g500
groupadd -g 499 g499
groupadd -g 60000 gtop
groupadd -g 60001 gover
limits "GID_MIN 1000" "GID_MAX 60000"
listed alice bob devs gtop many
limits "GID_MIN 500" "GID_MAX 60000"
listed alice bob devs g500 g999 gtop many wheel
limits "GID_MIN 1001" "GID_MAX 60001"
listed bob devs gover gtop many
CASE="values missing"
limits
listed alice bob devs gtop many
CASE="file missing"
rm /etc/login.defs
listed alice bob devs gtop many
pass
