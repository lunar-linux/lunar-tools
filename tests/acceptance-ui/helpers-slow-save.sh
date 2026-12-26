# Shared setup for the slow save tests of AC-30. Source after helpers.sh and
# helpers-more.sh.
# shellcheck shell=bash
T=" alice (UID 1000, group alice) "
K=" SSH keys for alice "
AK=/home/alice/.ssh/authorized_keys
put_keys alice "$(genkey a1)" "$(genkey a2)"
state() { stat -c '%a %U:%G' "$AK"; sha256sum "$AK"; }
before=$(state)

# Which program writes the file is not fixed, so every likely one is slow, but
# only as alice and only once the deletion has been confirmed. dd also reads the
# keys, so it is slow only when it is given an output file.
# slow_writes SECONDS [then-real [PROGRAM...]]
slow_writes() {
  local c real delay programs=("${@:3}")
  [ ${#programs[@]} -gt 0 ] || programs=(mktemp cat mv chmod cp tee install ln sync dd)
  rm -rf /ddlog
  mkdir -m 777 /ddlog
  : > /ddlog/slowed
  chmod 666 /ddlog/slowed
  for c in "${programs[@]}"; do
    real=$(PATH=/usr/bin:/bin command -v "$c")
    if [ "${2-}" = then-real ]; then
      delay="sleep $1"
    else
      delay="exec sleep $1"
    fi
    cat > "$DLG/stubs/$c" <<EOS
#!/bin/bash
slow() {
  [ -e /ddlog/armed ] && [ "\$(id -u)" = 1000 ] || return 1
  [ $c != dd ] && return 0
  case " \$*" in *" of="*) return 0 ;; esac
  return 1
}
if slow "\$@"; then
  echo $c >> /ddlog/slowed
  $delay
fi
exec $real "\$@"
EOS
    chmod 755 "$DLG/stubs/$c"
  done
  # time every dialog; arm at the confirmation, disarm at the error
  rm -f "$DLG/times"
  cat > "$DLG/stubs/dialog" <<'EOS'
#!/bin/bash
date +%s%3N >> /tmp/dlg/times
for a in "$@"; do
  case $a in
    " Delete SSH key ") : > /ddlog/armed ;;
    " SSH key error ") rm -f /ddlog/armed ;;
  esac
done
exec /tmp/dlg/bin/dialog "$@"
EOS
  chmod 755 "$DLG/stubs/dialog"
}

delete_slowly() {
  new_run
  open_user alice
  step "$T" pick "SSH keys"
  step "$K" pick 1
  step " SSH key 1 for alice " pick Delete
  step " Delete SSH key " yes; confirm=$STEP
  step " SSH key error " ok; err=$STEP
  opt "$K" cancel
  close_user alice
  run_luser_long
  [ -s /ddlog/slowed ] || fail "nothing run as alice was slowed while saving"
  assert_eq "$(dlg $err type)" msgbox "error dialog type"
  local text prefix="Could not save the SSH keys for alice:"
  text=$(dlg $err norm)
  assert_eq "${text:0:${#prefix}}" "$prefix" "start of the error"
  local took=$(($(shown_at $err) - $(shown_at $confirm)))
  [ "$took" -le 10000 ] || fail "the error took $took ms"
  assert_eq "$(state)" "$before" "key file unchanged"
}
