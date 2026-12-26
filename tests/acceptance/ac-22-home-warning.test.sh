#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-22: warning when the home directory makes sshd ignore the keys
check() { # check MODE OWNER WARNING
  CASE="home $1 $2"
  reset_ssh
  chown "$2" "$AHOME"
  chmod "$1" "$AHOME"
  home=$(stat -c '%a %U:%G %i' "$AHOME")
  new_run
  open_keys
  warns=()
  for line in "$ED1 a" "$ED2 b"; do
    add_box "$line"
    if [ -n "$3" ]; then
      step "$T_WARN" msg
      warns+=("$STEP")
    fi
  done
  close_keys
  run_luser
  for at in ${warns[@]+"${warns[@]}"}; do
    assert_msg "$at" "$3"
  done
  assert_lines "$AK" "$ED1 a" "$ED2 b"
  assert_eq "$(stat -c '%a %U:%G %i' "$AHOME")" "$home" "home directory unchanged"
}
check 0775 alice "/home/alice is writable by group or others (0775). sshd will ignore these keys until this is fixed."
check 0757 alice "/home/alice is writable by group or others (0757). sshd will ignore these keys until this is fixed."
check 0755 bob "/home/alice is owned by bob. sshd will ignore these keys until this is fixed."
check 0755 root ""
check 0755 alice ""

pass
