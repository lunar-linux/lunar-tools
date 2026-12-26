# Extra setup for tests with long lines. Source after helpers.sh.
# shellcheck shell=bash
#
# A wrapper in front of the scripted dialog adds:
#   - --form: shown to the scripted dialog as an input box with the same title,
#     text and initial value; the log entry is marked, and the answer gets the
#     newline that a real form prints.
#   - crash steps: the input box ends with exit status 139.
#   - live boxes: for the title in $LIVE_TITLE, input and form boxes are the
#     real dialog, outside the step script.

mkdir -p "$DLG/long"
cat > "$DLG/long/dialog" <<'PY'
#!/usr/bin/python3
import os, select, subprocess, sys, termios, tty

D = '/tmp/dlg'
SCRIPTED = D + '/bin/dialog'
args = sys.argv[1:]

def rd(path, default=''):
    try:
        with open(path, errors='surrogateescape') as f:
            return f.read()
    except OSError:
        return default

def wr(path, text):
    with open(path, 'w', errors='surrogateescape') as f:
        f.write(text)

form = '--form' in args
box = form or '--inputbox' in args
title = args[args.index('--title') + 1] if '--title' in args else ''
inner, text, initial = args, '', ''
if box:
    at = args.index('--form' if form else '--inputbox')
    tail = [a for a in args[at + 1:] if a != '--']
    text = tail[0]
    pos = 7 if form else 3
    initial = tail[pos] if len(tail) > pos else ''
    if form:
        inner = args[:at] + ['--inputbox', '--', text, tail[1], tail[2], '--', initial]

if box and os.environ.get('LIVE_TITLE') == title:
    # once the error has been shown, leave any reopened box
    if os.path.exists(D + '/live/refused'):
        sys.exit(1)
    n = int(rd(D + '/live/count', '0')) + 1
    if n > 3:
        wr(D + '/problems', 'more than 3 boxes without an error message\n')
        sys.exit(1)
    wr(D + '/live/count', str(n))
    wr(D + '/live/%d.kind' % n, 'form' if form else 'inputbox')
    wr(D + '/live/%d.init' % n, initial)
    wr(D + '/live/ready', str(n))
    rc = subprocess.call(['/usr/bin/dialog'] + args)
    if rc < 0:
        rc = 128 - rc
    wr(D + '/live/%d.rc' % n, str(rc))
    sys.exit(rc)

if title == ' SSH key error ' and os.path.isdir(D + '/live'):
    wr(D + '/live/refused', '')

step = '%s/steps/%d' % (D, int(rd(D + '/pos', '0')) + 1)
crash = os.path.exists(step + '/crash')
pasting = os.path.exists(step + '/crashpaste')
if not (form or crash or pasting):
    os.execv(SCRIPTED, ['dialog'] + args)

p = subprocess.run([SCRIPTED] + inner, stdout=subprocess.PIPE)
if os.path.exists(D + '/broken'):
    sys.exit(p.returncode)
log = '%s/log/%s' % (D, rd(D + '/calls'))
wr(log + '/widget', 'form' if form else 'inputbox')

if pasting:
    # crash while the paste is still arriving: take the first bytes only
    fd = os.open('/dev/tty', os.O_RDWR)
    old = termios.tcgetattr(fd)
    try:
        tty.setcbreak(fd, termios.TCSANOW)
        wr(D + '/ready', os.path.basename(step))
        if not select.select([fd], [], [], 10)[0]:
            wr(D + '/problems', 'the paste never arrived\n')
        else:
            os.read(fd, 64)
    finally:
        termios.tcsetattr(fd, termios.TCSANOW, old)
    sys.stdout.buffer.write(os.fsencode(rd(step + '/out')))
    sys.exit(139)

sys.stdout.buffer.write(p.stdout)
if crash:
    sys.exit(139)
if form and p.returncode == 0:
    sys.stdout.buffer.write(b'\n')
sys.exit(p.returncode)
PY
chmod +x "$DLG/long/dialog"
export PATH="$DLG/long:$PATH"

# Like the pty driver in helpers.sh, but a paste arrives 200 bytes every 50 ms.
cat > "$DLG/long/ptyslow.py" <<'PY'
import fcntl, os, pty, select, signal, struct, sys, termios, time

D = '/tmp/dlg'
pid, fd = pty.fork()
if pid == 0:
    os.environ['DLG_PTY'] = '1'
    os.execvp('bash', ['bash', sys.argv[1]])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 50, 200, 0, 0))
os.set_blocking(fd, False)
pending, tail = b'', b''
start = last = sent = time.time()
while True:
    due = pending and time.time() - sent >= 0.05
    r, w, _ = select.select([fd], [fd] if due else [], [], 0.02)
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
        pending = pending[os.write(fd, pending[:200]):]
        sent = time.time()
    if os.path.exists(D + '/ready') and time.time() - last > 1.0:
        n = open(D + '/ready').read()
        os.unlink(D + '/ready')
        pending = open('%s/steps/%s/value' % (D, n), 'rb').read()
        open(D + '/pasted', 'w').close()
    if time.time() - start > 30:
        with open(D + '/problems', 'a') as f:
            f.write('pty run timed out; screen tail: %r\n' % tail[-600:])
        os.killpg(pid, signal.SIGKILL)
        break
os.waitpid(pid, 0)
PY

# Driver for live boxes: types /tmp/dlg/live/line into an empty box, and Enter
# only while the box is still open.
cat > "$DLG/long/ptylive.py" <<'PY'
import fcntl, os, pty, select, signal, struct, sys, termios, time

D = '/tmp/dlg'
L = D + '/live'
pid, fd = pty.fork()
if pid == 0:
    os.environ['DLG_PTY'] = '1'
    os.execvp('bash', ['bash', sys.argv[1]])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 50, 200, 0, 0))
os.set_blocking(fd, False)
pending, tail, box = b'', b'', None
start = last = time.time()
while True:
    if pending and os.path.exists('%s/%s.rc' % (L, box)):
        pending = b''  # the box is gone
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
    if w and not os.path.exists('%s/%s.rc' % (L, box)):
        try:
            pending = pending[os.write(fd, pending[:200]):]
        except BlockingIOError:
            pass
    if os.path.exists(L + '/ready') and time.time() - last > 1.0:
        box = open(L + '/ready').read()
        os.unlink(L + '/ready')
        empty = os.path.getsize('%s/%s.init' % (L, box)) == 0
        pending = (open(L + '/line', 'rb').read() if empty else b'') + b'\r'
        open(D + '/pasted', 'w').close()
    if time.time() - start > 50:
        with open(D + '/problems', 'a') as f:
            f.write('pty run timed out; screen tail: %r\n' % tail[-600:])
        os.killpg(pid, signal.SIGKILL)
        break
os.waitpid(pid, 0)
PY

# crash_step TITLE [RETURNED]: an input box that returns RETURNED and exits 139
crash_step() {
  step "$1" typed "${2-}"
  : > "$DLG/steps/$STEP/crash"
}
# crash_paste_step TITLE PASTE [RETURNED]: PASTE arrives on the terminal, the box
# exits 139 while it is still arriving
crash_paste_step() {
  step "$1" typed "$2"
  : > "$DLG/steps/$STEP/crashpaste"
  printf '%s' "${3-}" > "$DLG/steps/$STEP/out"
}
run_luser_slow_pty() {
  timeout 45 python3 "$DLG/long/ptyslow.py" "$LUSER" </dev/null >/tmp/luser.out 2>/tmp/luser.err \
    || fail "pty driver failed"
  check_run
}
run_luser_live() { # run_luser_live TITLE LINE
  mkdir -p "$DLG/live"
  printf '%s' "$2" > "$DLG/live/line"
  LIVE_TITLE=$1 timeout 55 python3 "$DLG/long/ptylive.py" "$LUSER" </dev/null \
    >/tmp/luser.out 2>/tmp/luser.err || fail "pty driver failed"
  check_run
}
live_report() { # which real boxes opened and how they ended
  local n
  for n in 1 2 3; do
    [ -f "$DLG/live/$n.kind" ] || continue
    printf 'live box %s: %s, initial %s bytes, exit %s\n' "$n" "$(cat "$DLG/live/$n.kind")" \
      "$(wc -c < "$DLG/live/$n.init")" "$(cat "$DLG/live/$n.rc" 2>/dev/null || echo none)"
  done
}

long_line() { # long_line PREFIX LENGTH: PREFIX padded with 'c' to LENGTH characters
  local pad
  pad=$(printf '%0*d' $(($2 - ${#1})) 0)
  printf '%s%s' "$1" "${pad//0/c}"
}
assert_form() { # assert_form STEP: that dialog was a --form box
  [ -f "$DLG/log/$1/widget" ] && [ "$(dlg "$1" widget)" = form ] \
    || fail "dialog $1 is not a --form box"
}
