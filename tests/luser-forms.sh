#!/bin/bash
#
# Tests for the keys in the forms of prog/luser. They press keys in the real
# dialog, so run them in a container that has it:
#
#   bash tests/acceptance/run.sh tests/luser-forms.sh

mkdir -p /etc/lunar /tmp/work
echo "TAB_ENTER_IFS=\$'\\t\\n'" > /etc/lunar/config

cat > /tmp/work/form.sh <<'C'
. /src/prog/luser
form " Test " "" "One" "" 0 "Two" "" 1 "Three" "" 0
ret=$?
echo "$ret ${FIELDS[0]}|${FIELDS[1]}|${FIELDS[2]}" > "$1"
C

cat > /tmp/work/keys.py <<'P'
import os, pty, select, sys, threading, time

NAMES = {'Tab': '\t', 'STab': '\x1b[Z', 'Enter': '\r', 'Esc': '\x1b',
         'Down': '\x1bOB', 'Up': '\x1bOA'}
LINUX = {'STab': '\x1b\t', 'Down': '\x1b[B', 'Up': '\x1b[A'}
BLUE = b'44m'   # the background of the screen, unless colors are off
failed = []
took = {}       # seconds from the last key to the result

def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w') as f:
        f.write(text)
    return path

def press(n, keys, term, env):
    """Press the keys in a form; return its result and what was drawn."""
    out = '/tmp/work/out%d' % n
    home = '/tmp/work/home%d' % n
    os.makedirs(home, exist_ok=True)
    env = {'PATH': os.environ['PATH'], 'LANG': 'C.UTF-8', 'TERM': term,
           'HOME': home, 'LINES': '24', 'COLUMNS': '80', **env}
    with fork_lock:
        pid, fd = pty.fork()
        if pid == 0:
            os.execvpe('bash', ['bash', '/tmp/work/form.sh', out], env)
    drawn = b''
    def drain(until=None):
        nonlocal drawn
        end = time.time() + 15
        while time.time() < end:
            if select.select([fd], [], [], 0.3)[0]:
                try:
                    data = os.read(fd, 65536)
                except OSError:
                    return
                if not data:
                    return
                drawn += data
            elif until is None or until in drawn:
                return
    drain(b'Back')
    for key in keys.split():
        pressed = time.time()
        name = LINUX.get(key) if term == 'linux' else None
        try:
            os.write(fd, (name or NAMES.get(key, key)).encode())
        except OSError:
            break
        drain()
    end = time.time() + 5
    while time.time() < end and not (os.path.exists(out) and os.path.getsize(out)):
        time.sleep(0.05)
    took[n] = time.time() - pressed
    result = open(out).read().strip() if os.path.exists(out) else 'still open'
    os.close(fd)
    os.waitpid(pid, 0)
    return result, drawn

def case(n, name, keys, want, term='xterm', colors=True, **env):
    got, drawn = press(n, keys, term, env)
    if got != want:
        failed.append('%s\n  expected: %s\n  actual:   %s' % (name, want, got))
    if (BLUE in drawn) != colors:
        failed.append('%s: colors expected: %s' % (name, colors))

fork_lock = threading.Lock()
# dialog ignores use_colors on the first line. No newline at the end.
OFF = 'use_shadow = OFF\nuse_colors = OFF'
write('/tmp/work/home20/.dialogrc', OFF)
rc = write('/tmp/work/rc', OFF)
on = write('/tmp/work/rc-on', 'use_colors = ON\n')
write('/tmp/work/home22/.dialogrc', OFF)

CASES = [
  (1, 'Tab goes to the next field', 'a Tab b Tab c Enter', '0 a|b|c'),
  (2, 'Shift+Tab goes back', 'a Tab b STab x Enter', '0 xa|b|'),
  (3, 'Tab after the last field is OK', 'a Tab Tab Tab Enter', '0 a||'),
  (4, 'Tab after OK is Back', 'a Tab Tab Tab Tab Enter', '1 ||'),
  (5, 'arrow keys still move', 'a Down b Down c Up x Enter', '0 a|xb|c'),
  (6, 'Enter in a field is OK', 'a Enter', '0 a||'),
  (7, 'Tab on the console', 'a Tab b Down c STab x Enter', '0 a|xb|c', 'linux'),
]
RC_CASES = [
  (20, '~/.dialogrc is kept', 'a Tab b Enter', '0 a|b|', {}, False),
  (21, 'DIALOGRC is kept', 'a Tab b Enter', '0 a|b|', {'DIALOGRC': rc}, False),
  (22, 'DIALOGRC before ~/.dialogrc', 'a Tab b Enter', '0 a|b|', {'DIALOGRC': on}, True),
]
def run(jobs):
    for t in jobs: t.start()
    for t in jobs: t.join()

run([threading.Thread(target=case, args=c) for c in CASES])
run([threading.Thread(target=case, args=(n, name, keys, want), kwargs=dict(colors=colors, **env))
     for n, name, keys, want, env, colors in RC_CASES])
write('/etc/dialogrc', OFF)
case(30, '/etc/dialogrc is kept', 'a Tab b Enter', '0 a|b|', colors=False)

os.unlink('/etc/dialogrc')
case(40, 'Esc is Back', 'a Tab b Esc', '255 ||')
if took[40] > 0.7:
    failed.append('Esc is Back: took %.2f seconds' % took[40])
case(41, 'ESCDELAY is kept', 'a Esc', '255 ||', ESCDELAY='1500')
if took[41] < 1.2:
    failed.append('ESCDELAY is kept: took %.2f seconds' % took[41])

total = len(CASES) + len(RC_CASES) + 3
for f in failed:
    print('FAIL: ' + f)
print('%d of %d passed' % (total - len({f.split('\n')[0].split(': colors')[0].split(': took')[0] for f in failed}), total))
sys.exit(1 if failed else 0)
P
exec python3 /tmp/work/keys.py
