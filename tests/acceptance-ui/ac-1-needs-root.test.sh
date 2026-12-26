#!/bin/bash
# AC-1: luser needs root
. "$(dirname "$0")/helpers.sh"
chmod -R 0777 "$DLG"   # a dialog shown to the non-root user would be logged

as_user() { su -s /bin/bash nobody -c "PATH=$DLG/bin:\$PATH; $1"; }

CASE="run"
rc=0
as_user 'timeout 15 bash /src/prog/luser' </dev/null >/tmp/o 2>/tmp/e || rc=$?
assert_eq "$rc" 1 "exit status"
assert_eq "$(cat /tmp/e)" "luser must be run as root" "stderr"
assert_eq "$(cat /tmp/o)" "" "stdout"
assert_eq "$(ls "$DLG/log")" "" "no dialog must be shown"

CASE="source"
rc=0
as_user "timeout 15 bash -c 'source /src/prog/luser'" </dev/null >/tmp/o 2>/tmp/e || rc=$?
assert_eq "$(cat /tmp/o)" "" "sourcing must print nothing on stdout"
assert_eq "$(cat /tmp/e)" "" "sourcing must print nothing on stderr"
assert_eq "$(ls "$DLG/log")" "" "sourcing must show no dialog"
pass
