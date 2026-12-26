#!/bin/bash
# AC-35: Members row of a group
. "$(dirname "$0")/helpers.sh"
groupadd devs
name() { printf "$1%0$(($2 - 1))d" 0; } # name LETTER LENGTH
join() { local IFS=,; echo "$*"; }

# check EXPECTED MEMBER...
check() {
  local want=$1 u
  shift
  for u in "$@"; do
    getent passwd "$u" >/dev/null || useradd -M "$u"
  done
  gpasswd -M "$(join "$@")" devs >/dev/null
  new_run
  open_group devs
  step "$(t_group devs)" cancel; screen=$STEP
  leave_groups
  run_luser
  assert_row $screen Members "$want"
  assert_no_cmds
}

CASE="no members"
check none
CASE="one member"
check alice alice
CASE="two members"
check alice,bob alice bob

A=$(name a 10) B=$(name b 10) C=$(name c 10)
for n in 6 7; do # 39 and 40 characters
  CASE="$((33 + n)) characters"
  D=$(name d $n)
  list=$(join "$A" "$B" "$C" "$D")
  assert_eq "${#list}" $((33 + n)) "fixture length"
  check "$list" "$A" "$B" "$C" "$D"
done

CASE="41 characters"
D=$(name d 8)
list=$(join "$A" "$B" "$C" "$D")
assert_eq "${#list}" 41 "fixture length"
check "${list:0:37}..." "$A" "$B" "$C" "$D"

CASE="the 37th character is a comma"
E=$(name e 12) F=$(name f 11) G=$(name g 11) H=$(name h 5)
list=$(join "$E" "$F" "$G" "$H")
assert_eq "${list:36:1}" , "fixture comma"
check "${list:0:37}..." "$E" "$F" "$G" "$H"

CASE="very long list"
many=()
for n in $(seq -w 1 60); do many+=("member$n"); done
list=$(join "${many[@]}")
check "${list:0:37}..." "${many[@]}"
pass
