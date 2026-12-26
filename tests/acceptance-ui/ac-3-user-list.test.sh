#!/bin/bash
# AC-3: User list
. "$(dirname "$0")/helpers.sh"
groupadd -r wheel
for g in charlie alpha bravo; do groupadd "$g"; done

usermod -c "Alice Smith" -s /bin/bash -G audio,wheel alice
put_keys alice "$(genkey a1)" "$(genkey a2)"
usermod -c "Bob Jones" -G users bob
usermod -L -e 1 bob
useradd -u 999 -r -m svc
useradd -m carol
useradd -m -c "Abcdefghij Klmnopqrstuvwxyz" -G charlie,bravo,alpha dave
useradd -m erin
put_keys erin "$(genkey e1)"
usermod -e 1 erin
useradd -m frank
set_password frank Secret-9
usermod -L frank
put_keys frank "# a comment" "" "this is not a key" "$(genkey f1)"
getent passwd nobody >/dev/null || fail "setup: no nobody user"

go_users; step "$T_USERS" cancel; step "$T_MAIN" cancel
list=2
run_luser

assert_menu $list "$T_USERS" "[new]" alice bob carol dave erin frank root "[system]"
assert_row $list "[new]" "Add a user"
assert_row $list alice "Alice Smith audio,wheel 2 SSH keys"
assert_row $list bob "Bob Jones users disabled"
assert_row $list carol ""
assert_row $list dave "Abcdefghij Klmnopq alpha,bravo,char"
assert_row $list erin "disabled"
assert_row $list frank "1 SSH key, 1 invalid"
assert_row $list root "root"
assert_row $list "[system]" "Show system accounts"
pass
