#!/bin/bash
# AC-10: User screen
. "$(dirname "$0")/helpers.sh"
groupadd -r wheel
useradd -m -U -s /bin/bash aaron
usermod -c "Alice Smith" -G wheel,audio alice
set_password alice Old-pass1
put_keys alice "$(genkey a1)" "$(genkey a2)"
T=" alice (UID 1000, group alice) "
ROWS=(Details Password Shell Groups "Primary group" "SSH keys" Login Sudo "Other info" Delete)

go_users
step "$T_USERS" pick alice
step "$T" pick Details; first=$STEP
step " Details for alice " cancel
step "$T" pick Shell; after_details=$STEP
step " Shell for alice " pick /bin/sh
step "*" yes
step "$T" cancel; after_shell=$STEP
step "$T_USERS" pick bob; list=$STEP
step " bob (UID 1001, group bob) " cancel; bob=$STEP
leave_users
run_luser

assert_menu $first "$T" "${ROWS[@]}"
assert_row $first Details "Alice Smith, /home/alice"
assert_row $first Password "set"
assert_row $first Shell "/bin/bash"
assert_row $first Groups "audio, wheel"
assert_row $first "Primary group" "alice"
assert_row $first "SSH keys" "2 keys"
assert_row $first Login "enabled"
assert_row $first Sudo "no"
assert_row $first "Other info" "room and phone numbers"
assert_row $first Delete ""

assert_cursor $after_details Details
assert_menu $after_shell "$T" "${ROWS[@]}"
assert_row $after_shell Shell "/bin/sh"
assert_cursor $after_shell Shell
assert_cursor $list alice
assert_row $bob Groups "none"
pass
