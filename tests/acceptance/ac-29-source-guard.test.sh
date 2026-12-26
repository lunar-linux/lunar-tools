#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-29: the menu only starts when luser is executed
CASE="sourced"
cat > /tmp/source-it.sh <<'SH'
#!/bin/bash
. /src/prog/luser
for f in msgbox main_menu edit_user_data set_user_password exec_command; do
  declare -F "$f" >/dev/null || echo "missing function $f"
done
echo "sourced-ok"
SH
rc=0
timeout 20 bash /tmp/source-it.sh </dev/null >/tmp/source.out 2>/tmp/luser.err || rc=$?
assert_eq "$(ls "$DLG/log" | wc -l)" "0" "number of dialogs opened by sourcing"
assert_eq "$rc" "0" "exit status of the sourcing script"
assert_eq "$(cat /tmp/source.out)" "sourced-ok" "functions defined after sourcing"

CASE="executed"
new_run
step "$T_MAIN" cancel
run_luser

pass
