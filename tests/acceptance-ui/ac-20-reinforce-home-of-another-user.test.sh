#!/bin/bash
# AC-20: no Delete home when another non-root user owns the home
. "$(dirname "$0")/helpers.sh"
T=" alice (UID 1000, group alice) "
M=" Delete alice "
save_state
for owner in bob:bob bob:alice; do
  CASE="home owned by $owner"
  restore_state; new_run
  chown "$owner" /home/alice
  open_user alice
  step "$T" pick Delete
  step "$M" cancel; menu=$STEP
  close_user alice
  run_luser
  assert_menu $menu "$M" "Keep home"
  assert_no_cmds
done
pass
