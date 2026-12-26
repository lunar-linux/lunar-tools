#!/bin/bash
# AC-32: Length of form fields
. "$(dirname "$0")/helpers.sh"
T=" alice (UID 1000, group alice) "

# limits STEP: "label<TAB>most characters the field takes" for each form field
limits() {
  python3 - "$DLG/log/$(cat "$DLG/steps/$1/call")/args" <<'PY'
import re, sys
args = open(sys.argv[1], errors='surrogateescape', newline='').read().split('\n')[:-1]
start = next(i for i, a in enumerate(args) if a in ('--form', '--mixedform'))
size = 8 if args[start] == '--form' else 9
pos, i = [], start + 1
while i < len(args):
    if args[i] == '--' and i + 1 < len(args):
        i += 1
    pos.append(args[i])
    i += 1
body = pos[4:]
if '--item-help' in args:
    size += 1
for k in range(0, len(body) - size + 1, size):
    label = re.sub(r'[\s:]+$', '', body[k].strip())
    flen, ilen = int(body[k + 6]), int(body[k + 7])
    # flen <= 0 is read only; an input length of 0 means the field length
    print('%s\t%d' % (label, 0 if flen <= 0 else (ilen or flen)))
PY
}
assert_limits() { # assert_limits STEP LABEL...
  local at=$1 want="" l
  shift
  assert_fields "$at" "$@"
  for l in "$@"; do want+="$l"$'\t'255$'\n'; done
  assert_eq "$(limits "$at")" "${want%$'\n'}" "most characters per field (step $at)"
}
ADD=(Username "Full name" "Home directory" Shell Password "Repeat password")

CASE="add a user, and reopened after a mistake"
go_users
step "$T_USERS" pick "[new]"
fill "$T_ADD" Username=Bad; first=$STEP
step "$T_ERR" ok
step "$T_ADD" cancel; again=$STEP
leave_users
run_luser
assert_limits $first "${ADD[@]}"
assert_limits $again "${ADD[@]}"

CASE="add a system user"
new_run
go_users
step "$T_USERS" pick "[system]"
step "$T_USERS" pick "[new system]"
step "$T_ADDSYS" cancel; form=$STEP
leave_users
run_luser
assert_limits $form Username "Full name" "Home directory" Shell

# user_form ROW TITLE LABEL...
user_form() {
  local r=$1 title=$2
  shift 2
  CASE="$title"
  new_run
  open_user alice
  step "$T" pick "$r"
  step "$title" cancel; local form=$STEP
  close_user alice
  run_luser
  assert_limits "$form" "$@"
}
user_form Password " Password for alice " "New password" "Repeat password"
user_form Details " Details for alice " Username "Full name" "Home directory"
user_form "Other info" " Other info for alice " Room "Work phone" "Home phone" Other
pass
