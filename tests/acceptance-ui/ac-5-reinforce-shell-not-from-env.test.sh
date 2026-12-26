#!/bin/bash
# AC-5: the Shell field holds /bin/bash whatever SHELL is
. "$(dirname "$0")/helpers.sh"
export SHELL=/bin/sh
go_users
step "$T_USERS" pick "[new]"
step "$T_ADD" cancel; form=$STEP
leave_users
run_luser
assert_field $form Shell /bin/bash
pass
