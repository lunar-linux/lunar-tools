# Extra shared setup for AC-28 to AC-38. Source after helpers.sh.
# shellcheck shell=bash

# Like run_luser, for runs that include deliberately slow key reads.
run_luser_long() {
  local rc=0
  PATH="$DLG/stubs:$DLG/bin:$PATH" timeout -k 2 50 bash "$LUSER" </dev/null \
    >/tmp/luser.out 2>/tmp/luser.err || rc=$?
  [ "$rc" -ne 124 ] && [ "$rc" -ne 137 ] || fail "luser timed out"
  check_run
}

# sized_keys USER BYTES: authorized_keys of exactly BYTES bytes holding one valid
# key, the rest comment lines
sized_keys() {
  rm -f /tmp/key-sized /tmp/key-sized.pub
  put_keys "$1" "$(genkey sized)"
  python3 - "$(pw "$1" 6)/.ssh/authorized_keys" "$2" <<'PY'
import sys
path, size = sys.argv[1], int(sys.argv[2])
data = open(path, 'rb').read()
left = size - len(data)
while left:
    n = left if left < 128 else 64
    data += b'#' * (n - 1) + b'\n'
    left -= n
open(path, 'wb').write(data)
PY
  assert_eq "$(stat -c %s "$(pw "$1" 6)/.ssh/authorized_keys")" "$2" "fixture: key file size"
}

# damaged_keys N: N lines with the right type and prefix that are no real key
damaged_keys() {
  local i
  for ((i = 1; i <= $1; i++)); do
    echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAA k$i"
  done
}

# stub_dd SECONDS [then-real]: a dd that records "UID RUID" of every call and
# sleeps. Without then-real it never reads anything.
stub_dd() {
  local real
  real=$(command -v dd)
  rm -rf /ddlog
  mkdir -m 777 /ddlog
  : > /ddlog/calls
  chmod 666 /ddlog/calls
  {
    echo '#!/bin/bash'
    echo 'echo "$(id -u) $(id -ru)" >> /ddlog/calls'
    if [ "${2-}" = then-real ]; then
      echo "sleep $1"
      echo "exec $real \"\$@\""
    else
      echo "exec sleep $1"
    fi
  } > "$DLG/stubs/dd"
  chmod 755 "$DLG/stubs/dd"
}

# Record when every dialog is shown, to time the screens.
time_dialogs() {
  rm -f "$DLG/times"
  cat > "$DLG/stubs/dialog" <<'EOS'
#!/bin/bash
date +%s%3N >> /tmp/dlg/times
exec /tmp/dlg/bin/dialog "$@"
EOS
  chmod 755 "$DLG/stubs/dialog"
}
shown_at() { # shown_at STEP -> milliseconds
  sed -n "$(cat "$DLG/steps/$1/call")p" "$DLG/times"
}
