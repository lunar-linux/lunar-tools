# Shared setup for the luser acceptance tests. Sourced inside the container.
# shellcheck shell=bash
set -eu
export TERM=xterm SHELL=/bin/bash

LUSER=/src/prog/luser
DLG=/tmp/dlg

T_MAIN=" Select an Option "
T_USERS=" Users "
T_KEYS=" SSH keys for alice "
T_ADD=" Add an SSH key for alice "
T_CONFIRM=" Delete SSH key "
T_ERR=" SSH key error "
T_WARN=" SSH key warning "
t_keymenu() { printf ' SSH key %s for alice ' "$1"; }
t_edit()    { printf ' Edit SSH key %s for alice ' "$1"; }

# ---------------------------------------------------------------- Lunar config
mkdir -p /etc/lunar
cat > /etc/lunar/config <<'CFG'
TAB_ENTER_IFS=$'\t\n'
TMPDIR=/tmp
temp_create() {
  local _tc_var="$1"
  shift
  local _tc_label="$*"
  local _tc_path
  if _tc_path=$(mktemp -p "$TMPDIR" -t "lunar.$(basename $0).$_tc_label.$$.XXXXXXXXXX") ; then
    eval "$_tc_var=\$_tc_path"
  else
    echo "ERROR: Cannot create temp file" >&2
    return 1
  fi
}
temp_destroy() {
  if [ -e "$1" ] ; then
    rm -f "$1"
  fi
}
CFG

# ---------------------------------------------------------------- users, keys
useradd -m -s /bin/bash alice
useradd -m -s /bin/bash bob
chmod 0755 /home/alice /home/bob
AHOME=/home/alice
t_props() { # t_props USER: the title of the user's screen
  printf ' %s (UID %s, group %s) ' "$1" "$(id -u "$1")" "$(id -gn "$1")"
}
T_PROPS=$(t_props alice)
SSHDIR=$AHOME/.ssh
AK=$SSHDIR/authorized_keys

mkdir -p /tmp/keys
genkey() { # genkey NAME TYPE [BITS] -> prints "<type> <base64>"
  ssh-keygen -q -t "$2" ${3:+-b "$3"} -N '' -C x -f "/tmp/keys/$1"
  cut -d' ' -f1,2 "/tmp/keys/$1.pub"
}
ED1=$(genkey ed1 ed25519)
ED2=$(genkey ed2 ed25519)
RSA1=$(genkey rsa1 rsa 2048)
CUT_SHORT='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ5D'

# ---------------------------------------------------------------- scripted dialog
mkdir -p "$DLG/bin"
cat > "$DLG/bin/dialog" <<'PY'
#!/usr/bin/python3
import os, select, subprocess, sys, termios, tty

D = '/tmp/dlg'
args = sys.argv[1:]
WIDGETS = ('--menu', '--inputbox', '--yesno', '--msgbox', '--textbox',
           '--passwordbox', '--checklist', '--radiolist', '--infobox', '--mixedform')
WITH_VALUE = ('--title', '--backtitle', '--ok-label', '--cancel-label', '--default-item',
              '--default-button', '--max-input', '--yes-label', '--no-label',
              '--extra-label', '--exit-label', '--help-label')

def rd(path, default=''):
    try:
        with open(path, errors='surrogateescape') as f:
            return f.read()
    except OSError:
        return default

def wr(path, text, mode='w'):
    with open(path, mode, errors='surrogateescape') as f:
        f.write(text)

opts, widget, rest = {}, None, []
i = 0
while i < len(args):
    a = args[i]
    if widget is None:
        if a in WIDGETS:
            widget = a
        elif a in WITH_VALUE:
            j = i + 1
            if j < len(args) and args[j] == '--':
                j += 1
            opts[a] = args[j] if j < len(args) else ''
            i = j
        else:
            opts[a] = True
    elif a == '--' and i + 1 < len(args):
        rest.append((args[i + 1], True))
        i += 1
    else:
        rest.append((a, False))
    i += 1

title = opts.get('--title', '')
kind = (widget or '--none')[2:]
pos = [r[0] for r in rest]
text = pos[0] if pos else ''
init = ''
items = []
if kind in ('inputbox', 'passwordbox') and len(rest) > 3:
    init = rest[3][0]
if kind == 'menu':
    size = 3 if ('--item-help' in opts or any(p == '--item-help' for p in pos)) else 2
    body = pos[4:]
    items = [body[k:k + size] for k in range(0, len(body) - size + 1, size)]

calls = int(rd(D + '/calls', '0')) + 1
wr(D + '/calls', str(calls))
log = '%s/log/%d' % (D, calls)
os.makedirs(log)
wr(log + '/args', '\n'.join(args))
wr(log + '/title', title)
wr(log + '/type', kind)
wr(log + '/text', text)
wr(log + '/norm', ' '.join(text.replace('\\n', ' ').split()))
wr(log + '/init', init)
wr(log + '/items', ''.join('%s\t%s\n' % (it[0].strip(' '), it[1].strip(' ')) for it in items))
defaultno = '--defaultno' in opts or opts.get('--default-button') == 'no' or '--defaultno' in pos
wr(log + '/defaultno', 'yes' if defaultno else 'no')

# Under the pty driver: input still queued on the terminal would reach this dialog.
if os.environ.get('DLG_PTY') and os.path.exists(D + '/pasted'):
    fd = os.open('/dev/tty', os.O_RDWR)
    old = termios.tcgetattr(fd)
    leaked = b''
    try:
        tty.setcbreak(fd, termios.TCSANOW)
        while select.select([fd], [], [], 0.3)[0]:
            chunk = os.read(fd, 4096)
            if not chunk:
                break
            leaked += chunk
    finally:
        termios.tcsetattr(fd, termios.TCSANOW, old)
    if leaked:
        wr(D + '/problems', 'pasted input reached dialog %r (%s): %r\n' % (title, kind, leaked[:200]), 'a')

def describe():
    return 'title=%r type=%s text=%r' % (title, kind, text[:200])

def broken(why):
    wr(D + '/problems', 'call %d: %s\n' % (calls, why), 'a')
    wr(D + '/broken', '1')
    sys.exit(255)

if os.path.exists(D + '/broken') or calls > 150:
    sys.exit(255)

n = int(rd(D + '/pos', '0')) + 1
step = '%s/steps/%d' % (D, n)
if not os.path.isdir(step):
    broken('dialog with no scripted answer: ' + describe())
want = rd(step + '/title')
action = rd(step + '/action')
value = rd(step + '/value')

if want == '*rest':
    sys.exit(0 if kind == 'msgbox' else 1)

if want.startswith('text:'):
    ok = title == '' and want[5:] in text
elif want == '*any':
    ok = True
else:
    ok = title == want
if not ok:
    broken('unexpected dialog (step %d expects %r, action %s): %s' % (n, want, action, describe()))
need = {'pick': ('menu',), 'typed': ('inputbox', 'mixedform', 'checklist'), 'keep': ('inputbox',),
        'paste': ('inputbox',), 'yes': ('yesno',), 'no': ('yesno',),
        'msg': ('msgbox',), 'results': ('textbox',)}
if action in need and kind not in need[action]:
    broken('step %d needs a %s dialog, got %s' % (n, '/'.join(need[action]), describe()))

wr(D + '/pos', str(n))
hook = rd(step + '/hook')
if hook:
    r = subprocess.run(['bash', '-ec', hook], stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    if r.returncode != 0:
        broken('hook failed: %s' % r.stderr.decode(errors='replace'))

if action in ('add', 'create', 'system'):
    button = {'add': '--extra-button', 'create': '--extra-button', 'system': '--help-button'}[action]
    if button not in opts or not items:
        broken('no %s button in %s' % (action, describe()))
    tags = [it[0] for it in items]
    tag = opts.get('--default-item', '')
    sys.stdout.write(('HELP ' if action == 'system' else '') + (tag if tag in tags else tags[0]))
    sys.exit(2 if action == 'system' else 3)
if action == 'pick':
    for it in items:
        if it[0].strip(' ') == value.strip(' '):
            sys.stdout.write(it[0])
            sys.exit(0)
    broken('menu %r has no item %r; items: %r' % (title, value, [it[0] for it in items]))
elif action == 'typed':
    sys.stdout.buffer.write(os.fsencode(value))
    sys.exit(0)
elif action == 'keep':
    sys.stdout.buffer.write(os.fsencode(init))
    sys.exit(0)
elif action == 'paste':
    wr(D + '/ready', str(n))
    sys.stdout.flush()
    os.execv('/usr/bin/dialog', ['dialog'] + args)
elif action in ('yes', 'msg', 'results'):
    sys.exit(0)
elif action in ('no', 'cancel'):
    sys.exit(1)
elif action == 'esc':
    sys.exit(255)
broken('unknown action ' + action)
PY
chmod +x "$DLG/bin/dialog"
export PATH="$DLG/bin:$PATH"

cat > "$DLG/ptyrun.py" <<'PY'
import fcntl, os, pty, select, signal, struct, sys, termios, time

D = '/tmp/dlg'
pid, fd = pty.fork()
if pid == 0:
    os.environ['DLG_PTY'] = '1'
    os.execvp('bash', ['bash', sys.argv[1]])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 50, 200, 0, 0))
os.set_blocking(fd, False)
pending, tail = b'', b''
start = last = time.time()
while True:
    r, w, _ = select.select([fd], [fd] if pending else [], [], 0.05)
    if r:
        try:
            chunk = os.read(fd, 65536)
        except BlockingIOError:
            chunk = None
        except OSError:
            break
        if chunk == b'':
            break
        if chunk:
            tail = (tail + chunk)[-3000:]
            last = time.time()
    if w:
        pending = pending[os.write(fd, pending[:1024]):]
    # paste in one go once the real input box has been drawn and is idle
    if os.path.exists(D + '/ready') and time.time() - last > 1.0:
        n = open(D + '/ready').read()
        os.unlink(D + '/ready')
        pending = open('%s/steps/%s/value' % (D, n), 'rb').read()
        open(D + '/pasted', 'w').close()
        last = time.time()
    if time.time() - start > 30:
        with open(D + '/problems', 'a') as f:
            f.write('pty run timed out; screen tail: %r\n' % tail[-600:])
        os.killpg(pid, signal.SIGKILL)
        break
os.waitpid(pid, 0)
PY

# ---------------------------------------------------------------- scripting
STEP=0
new_run() {
  rm -rf "$DLG/steps" "$DLG/log" "$DLG/problems" "$DLG/broken" "$DLG/ready" "$DLG/pasted" "$DLG/calls" "$DLG/pos"
  mkdir -p "$DLG/steps" "$DLG/log"
  STEP=0
}
new_run

# step TITLE ACTION [VALUE] [HOOK]
step() {
  STEP=$((STEP + 1))
  mkdir -p "$DLG/steps/$STEP"
  printf '%s' "$1" > "$DLG/steps/$STEP/title"
  printf '%s' "$2" > "$DLG/steps/$STEP/action"
  printf '%s' "${3-}" > "$DLG/steps/$STEP/value"
  printf '%s' "${4-}" > "$DLG/steps/$STEP/hook"
}
# cancel every further dialog (message boxes are acknowledged)
step_rest() { step '*rest' cancel; }

open_props() { # open_props USER
  T_PROPS=$(t_props "$1")
  step "$T_MAIN" pick "Users"
  if [ "$1" != root ] && [ "$(id -u "$1")" -lt 1000 ]; then
    step "$T_USERS" system
  fi
  step "$T_USERS" pick "$1"
}
close_all() {
  step "$T_PROPS" cancel
  step "$T_USERS" cancel
  step "$T_MAIN" cancel
}
open_keys() { # alice's SSH keys; the next dialog is the key list
  open_props alice
  step "$T_PROPS" pick "SSH keys"
}
close_keys() {
  step "$T_KEYS" cancel
  close_all
}
add_box() { # from the key list: choose [new] and type LINE
  step "$T_KEYS" pick "[new]"
  step "$T_ADD" typed "$1"
}
key_action() { # key_action N Edit|Delete, from the key list
  step "$T_KEYS" pick "$1"
  step "$(t_keymenu "$1")" pick "$2"
}

check_run() {
  if [ -s "$DLG/problems" ]; then
    fail "dialog script: $(cat "$DLG/problems")"
  fi
  local pos=0
  [ -f "$DLG/pos" ] && pos=$(cat "$DLG/pos")
  if [ "$STEP" -gt 0 ] && [ "$(cat "$DLG/steps/$STEP/title")" = "*rest" ]; then
    [ "$pos" -eq $((STEP - 1)) ] || fail "only $pos of $((STEP - 1)) scripted dialogs were shown"
  else
    [ "$pos" -eq "$STEP" ] || fail "only $pos of $STEP scripted dialogs were shown"
  fi
}

run_luser() {
  local rc=0
  timeout 30 bash "$LUSER" </dev/null >/tmp/luser.out 2>/tmp/luser.err || rc=$?
  [ "$rc" -ne 124 ] || fail "luser timed out"
  check_run
}

run_luser_pty() {
  timeout 45 python3 "$DLG/ptyrun.py" "$LUSER" </dev/null >/tmp/luser.out 2>/tmp/luser.err \
    || fail "pty driver failed"
  check_run
}

# ---------------------------------------------------------------- assertions
CASE=""
fail() {
  echo "FAIL${CASE:+ [$CASE]}: $*"
  local n
  echo "--- dialogs shown"
  for n in $(ls "$DLG/log" 2>/dev/null | sort -n); do
    echo "  $n: $(cat "$DLG/log/$n/type") title='$(cat "$DLG/log/$n/title")' text='$(head -c 200 "$DLG/log/$n/norm")'"
  done
  if [ -s /tmp/luser.err ]; then
    echo "--- luser stderr"
    tail -n 15 /tmp/luser.err
  fi
  exit 1
}
assert_eq() { # assert_eq ACTUAL EXPECTED WHAT
  [ "$1" = "$2" ] || fail "$3
  expected: $(printf '%q' "$2")
  actual:   $(printf '%q' "$1")"
}
assert_contains() { # assert_contains HAYSTACK NEEDLE WHAT
  case "$1" in
    *"$2"*) ;;
    *) fail "$3
  expected to contain: $(printf '%q' "$2")
  actual:              $(printf '%q' "$1")" ;;
  esac
}
dlg() { cat "$DLG/log/$1/$2"; } # dlg STEP field
assert_msg()  { assert_eq "$(dlg "$1" norm)" "$2" "message text of dialog $1"; }
assert_init() { assert_eq "$(dlg "$1" init)" "$2" "initial text of input box (dialog $1)"; }

# assert_keylist STEP [VALUE...]: exactly [new] followed by 1..n with these values
assert_keylist() {
  local at=$1 i=0 want v
  shift
  want=$'[new]\tAdd a new key'
  for v in "$@"; do
    i=$((i + 1))
    want+=$'\n'"$i"$'\t'"$v"
  done
  assert_eq "$(dlg "$at" items)" "$want" "key list items (dialog $at)"
}

prop_value() { # prop_value STEP TAG
  awk -F'\t' -v t="$2" '$1 == t { print $2 }' "$DLG/log/$1/items"
}
assert_sshkeys_row() { # assert_sshkeys_row STEP VALUE
  local tags
  tags="|$(cut -f1 "$DLG/log/$1/items" | tr '\n' '|')"
  assert_contains "$tags" "|Primary group|SSH keys|Login|" "SSH keys row between Primary group and Login"
  assert_eq "$(prop_value "$1" "SSH keys")" "$2" "SSH keys value"
}

assert_content() { # assert_content PATH EXACT_BYTES
  [ -f "$1" ] && [ ! -L "$1" ] || fail "$1 is not a regular file (or is missing)"
  printf '%s' "$2" | cmp -s - "$1" || fail "content of $1
  expected: $(printf '%q' "$2")
  actual:   $(printf '%q' "$(cat "$1"; printf x)") (trailing x added by the test)"
}
assert_lines() { # assert_lines PATH LINE...: each line newline-terminated
  local path=$1 want
  shift
  want=$(printf '%s\n' "$@"; printf x)
  assert_content "$path" "${want%x}"
}
assert_stat() { # assert_stat PATH "MODE user:group"
  [ -e "$1" ] || fail "$1 does not exist"
  assert_eq "$(stat -c '%a %U:%G' "$1")" "$2" "mode and owner of $1"
}
snap() { # state of paths: type, mode, owner, inode, links, target, content
  local p
  for p in "$@"; do
    if [ -e "$p" ] || [ -L "$p" ]; then
      find "$p" -printf '%p %y %m %u:%g %i %n %l\n' | sort
      find "$p" -type f -exec sha256sum {} + | sort
    else
      echo "$p absent"
    fi
  done
}

# ---------------------------------------------------------------- fixtures
reset_ssh() { rm -rf "$SSHDIR"; }
mk_sshdir() {
  mkdir -p "$SSHDIR"
  chown alice:"$(id -gn alice)" "$SSHDIR"
  chmod 0700 "$SSHDIR"
}
put_raw() { # authorized_keys with exactly these bytes, 0600 alice
  mk_sshdir
  printf '%s' "$1" > "$AK"
  chown alice:"$(id -gn alice)" "$AK"
  chmod 0600 "$AK"
}
put_keys() { # one newline-terminated line per argument
  local c
  c=$(printf '%s\n' "$@"; printf x)
  put_raw "${c%x}"
}
pass() { echo "PASS"; }
