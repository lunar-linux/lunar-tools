#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-20: every save repairs ownership and modes
setup() {
  reset_ssh
  put_keys "$ED1 a"
  printf 'Host *\n' > "$SSHDIR/config"
  chown root:root "$SSHDIR" "$AK" "$SSHDIR/config"
  chmod 0755 "$SSHDIR"
  chmod 0644 "$AK" "$SSHDIR/config"
}
home_state() { stat -c '%a %U:%G %i' "$AHOME"; ls -A "$AHOME"; }

CASE="open the list without saving"
setup
before=$(snap "$AHOME")
open_keys
close_keys
run_luser
assert_eq "$(snap "$AHOME")" "$before" "nothing changed by opening the list"

for group in alice users; do
  [ "$group" = alice ] || usermod -g users alice
  for op in add edit delete; do
    CASE="$op, primary group $group"
    setup
    config=$(snap "$SSHDIR/config")
    home=$(home_state)
    new_run
    open_keys
    case $op in
      add) add_box "$ED2 b" ;;
      edit) key_action 1 Edit; step "$(t_edit 1)" typed "$ED2 b" ;;
      delete) key_action 1 Delete; step "$T_CONFIRM" yes ;;
    esac
    close_keys
    run_luser
    case $op in
      add) assert_lines "$AK" "$ED1 a" "$ED2 b" ;;
      edit) assert_lines "$AK" "$ED2 b" ;;
      delete) assert_content "$AK" "" ;;
    esac
    assert_stat "$SSHDIR" "700 alice:$group"
    assert_stat "$AK" "600 alice:$group"
    assert_eq "$(snap "$SSHDIR/config")" "$config" ".ssh/config unchanged"
    assert_eq "$(home_state)" "$home" "home directory unchanged"
  done
done

pass
