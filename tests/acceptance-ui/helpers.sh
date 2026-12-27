# Shared setup for the luser interface acceptance tests. Sourced inside the container.
# shellcheck shell=bash
set -eu
export TERM=xterm SHELL=/bin/bash LC_ALL=C
unset SUDO_USER SUDO_UID SUDO_GID SUDO_COMMAND

LUSER=/src/prog/luser
DLG=/tmp/dlg

T_MAIN=" Select an Option "
T_USERS=" Users "
T_GROUPS=" Groups "
T_ADD=" Add a user "
T_ADDSYS=" Add a system user "
T_ADDGRP=" Add a group "
T_ERR=" Error "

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

# ---------------------------------------------------------------- users
useradd -m -U -s /bin/bash alice
useradd -m -U -s /bin/bash bob

# ---------------------------------------------------------------- scripted dialog
mkdir -p "$DLG/bin" "$DLG/stubs" "$DLG/real"
cat > "$DLG/bin/dialog" <<'PY'
#!/usr/bin/python3
import os, re, sys

D = '/tmp/dlg'
args = sys.argv[1:]
WIDGETS = ('--menu', '--radiolist', '--checklist', '--form', '--mixedform', '--inputbox',
           '--yesno', '--msgbox', '--textbox', '--passwordbox', '--passwordform', '--infobox')
FLAGS = ('--stdout', '--defaultno', '--separate-output', '--insecure', '--cr-wrap',
         '--no-nl-expand', '--item-help', '--no-tags', '--no-items', '--no-collapse',
         '--colors', '--no-shadow', '--shadow', '--clear', '--no-cancel', '--nocancel',
         '--no-ok', '--nook', '--scrollbar', '--ascii-lines', '--no-lines', '--visit-items',
         '--keep-tite', '--no-mouse', '--trim', '--single-quoted', '--quoted', '--tab-correct',
         '--no-kill', '--erase-on-exit', '--keep-window', '--last-key', '--print-maxsize')
WITH_VALUE = ('--title', '--backtitle', '--ok-label', '--cancel-label', '--yes-label',
              '--no-label', '--default-item', '--default-button', '--max-input',
              '--extra-label', '--exit-label', '--help-label', '--hline', '--hfile',
              '--aspect', '--output-separator', '--separator', '--column-separator',
              '--tab-len', '--week-start', '--timeout', '--sleep')

def rd(path, default=''):
    try:
        with open(path, errors='surrogateescape', newline='') as f:
            return f.read()
    except OSError:
        return default

def wr(path, text, mode='w'):
    with open(path, mode, errors='surrogateescape', newline='') as f:
        f.write(text)

def out(text):
    sys.stdout.buffer.write(os.fsencode(text))
    sys.exit(0)

opts, widget, pos = {}, None, []
i = 0
while i < len(args):
    a = args[i]
    if a == '--' and i + 1 < len(args):
        i += 1
        pos.append(args[i])
    elif a in WIDGETS and widget is None:
        widget = a
    elif a in FLAGS:
        opts[a] = True
    elif a in WITH_VALUE:
        i += 1
        if i < len(args) and args[i] == '--':
            i += 1
        opts[a] = args[i] if i < len(args) else ''
    elif widget is None and a.startswith('--'):
        opts[a] = True
    else:
        pos.append(a)
    i += 1

title = opts.get('--title', '')
kind = (widget or '--none')[2:]
text = pos[0] if pos else ''
if kind == 'textbox':
    text = rd(text)
if '--no-nl-expand' not in opts:
    text = text.replace('\\n', '\n')

helpcol = 1 if '--item-help' in opts else 0
items, fields = [], []
init = ''
if kind == 'menu':
    size = (1 if '--no-items' in opts else 2) + helpcol
    body = pos[4:]
    for k in range(0, len(body) - size + 1, size):
        items.append([body[k], '' if '--no-items' in opts else body[k + 1], ''])
elif kind in ('checklist', 'radiolist'):
    size = (2 if '--no-items' in opts else 3) + helpcol
    body = pos[4:]
    for k in range(0, len(body) - size + 1, size):
        row = body[k:k + size - helpcol]
        items.append([row[0], '' if len(row) == 2 else row[1], row[-1].lower()])
elif kind in ('form', 'mixedform'):
    size = (8 if kind == 'form' else 9) + helpcol
    body = pos[4:]
    if len(body) % size:
        wr(D + '/problems', 'form %r: %d item arguments is not a multiple of %d\n' % (title, len(body), size), 'a')
    for k in range(0, len(body) - size + 1, size):
        label = re.sub(r'[\s:]+$', '', body[k].strip())
        hidden = kind == 'mixedform' and int(body[k + 8] or 0) % 2 == 1
        fields.append([label, body[k + 3], 'hidden' if hidden else ''])
elif kind in ('inputbox', 'passwordbox'):
    init = pos[3] if len(pos) > 3 else ''

calls = int(rd(D + '/calls', '0')) + 1
wr(D + '/calls', str(calls))
log = '%s/log/%d' % (D, calls)
os.makedirs(log)
flat = lambda s: ' '.join(s.split())
wr(log + '/args', '\n'.join(args) + '\n')
wr(log + '/title', title)
wr(log + '/type', kind)
wr(log + '/lines', ''.join(l.strip() + '\n' for l in text.split('\n')))
wr(log + '/norm', flat(text))
wr(log + '/init', init)
wr(log + '/items', ''.join('%s\t%s\t%s\n' % (t.rstrip(' '), flat(d), s) for t, d, s in items))
wr(log + '/fields', ''.join('%s\t%s\t%s\n' % tuple(f) for f in fields))
defaultno = '--defaultno' in opts or opts.get('--default-button') == 'no'
wr(log + '/defaultno', 'yes' if defaultno else 'no')
for name in ('default-item', 'ok-label', 'cancel-label', 'yes-label', 'no-label',
             'extra-label', 'help-label'):
    wr(log + '/' + name, opts.get('--' + name, ''))

def describe():
    return 'title=%r type=%s text=%r' % (title, kind, flat(text)[:300])

def broken(why):
    wr(D + '/problems', 'call %d: %s\n' % (calls, why), 'a')
    wr(D + '/broken', '1')
    sys.exit(255)

if os.path.exists(D + '/broken') or calls > 200:
    sys.exit(255)
if '--stdout' not in opts:
    broken('dialog called without --stdout: ' + describe())

NEED = {'pick': ('menu', 'radiolist'), 'check': ('checklist',), 'fill': ('form', 'mixedform'),
        'type': ('inputbox', 'passwordbox'), 'add': ('menu',), 'create': ('menu',), 'system': ('menu',), 'yes': ('yesno',), 'no': ('yesno',),
        'escq': ('yesno',)}

n = int(rd(D + '/pos', '0')) + 1
while True:
    step = '%s/steps/%d' % (D, n)
    if not os.path.isdir(step):
        broken('dialog with no scripted answer: ' + describe())
    want = rd(step + '/title')
    action = rd(step + '/action')
    value = rd(step + '/value')
    if want == '*':
        ok = title != ' Error '
    elif want.startswith('re:'):
        ok = re.fullmatch(want[3:], title) is not None
    else:
        ok = title == want
    ok = ok and (action not in NEED or kind in NEED[action])
    if ok:
        break
    if os.path.exists(step + '/opt'):
        n += 1
        continue
    broken('unexpected dialog (step %d expects %r, action %s): %s' % (n, want, action, describe()))

wr(D + '/pos', str(n))
wr(step + '/call', str(calls))

if action == 'cancel':
    sys.exit(1)
if action in ('esc', 'escq'):
    sys.exit(255)
if action == 'no':
    sys.exit(1)
if action == 'yes':
    sys.exit(0)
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
        if it[0].rstrip(' ') == value:
            out(it[0])
    broken('%s %r has no item %r; items: %r' % (kind, title, value, [it[0] for it in items]))
if action == 'type':
    out(value)
if action == 'check':
    if '--separate-output' not in opts:
        broken('checklist without --separate-output: ' + describe())
    tags = [it[0] for it in items]
    on = {it[0] for it in items if it[2] == 'on'}
    for change in value.split():
        if change == '-*':
            on = set()
            continue
        if change[1:] not in tags:
            broken('checklist %r has no item %r; items: %r' % (title, change[1:], tags))
        if change[0] == '+':
            on.add(change[1:])
        else:
            on.discard(change[1:])
    out(''.join(t + '\n' for t in tags if t in on))
if action == 'fill':
    changes = dict(l.split('=', 1) for l in value.split('\n') if l)
    labels = [f[0] for f in fields]
    for label in changes:
        if label not in labels:
            broken('form %r has no field %r; fields: %r' % (title, label, labels))
    out(''.join(changes.get(f[0], f[1]) + '\n' for f in fields))
if action == 'ok':
    if kind in ('form', 'mixedform'):
        out(''.join(f[1] + '\n' for f in fields))
    if kind == 'checklist':
        out(''.join(it[0] + '\n' for it in items if it[2] == 'on'))
    if kind in ('inputbox', 'passwordbox'):
        out(init)
    if kind in ('msgbox', 'textbox', 'yesno', 'infobox'):
        sys.exit(0)
    broken('cannot answer OK to ' + describe())
broken('unknown action ' + action)
PY
chmod +x "$DLG/bin/dialog"

# ---------------------------------------------------------------- command recorder
# Every account changing command is logged to $DLG/cmds (shell quoted), and the
# Nth one of a run fails when $DLG/fail_at holds N.
cat > "$DLG/stubs/.wrapper" <<'WRAP'
#!/bin/bash
name=${0##*/}
real=$(cat "/tmp/dlg/real/$name")
for a in "$@"; do
  case "$name:$a" in
    passwd:-S|passwd:--status|chage:-l|chage:--list) exec "$real" "$@" ;;
  esac
done
line=$name
for a in "$@"; do line+=" $(printf '%q' "$a")"; done
# how many dialogs had been shown when this command ran
cat /tmp/dlg/calls >> /tmp/dlg/cmd_calls 2>/dev/null && echo >> /tmp/dlg/cmd_calls || echo 0 >> /tmp/dlg/cmd_calls
echo "$line" >> /tmp/dlg/cmds
n=$(wc -l < /tmp/dlg/cmds)
if [ -f /tmp/dlg/fail_at ] && [ "$n" -eq "$(cat /tmp/dlg/fail_at)" ]; then
  [ -t 0 ] || cat >/dev/null
  echo "simulated failure of $name" >&2
  exit 1
fi
[ -f /tmp/dlg/chatty ] && echo "chatty output of $name"
exec "$real" "$@"
WRAP
chmod +x "$DLG/stubs/.wrapper"
for c in useradd usermod userdel groupadd groupmod groupdel gpasswd chpasswd passwd chsh chfn chage; do
  command -v "$c" > "$DLG/real/$c"
  cp "$DLG/stubs/.wrapper" "$DLG/stubs/$c"
done

# ---------------------------------------------------------------- scripting
STEP=0
new_run() {
  rm -rf "$DLG/steps" "$DLG/log" "$DLG/problems" "$DLG/broken" "$DLG/calls" "$DLG/pos" \
         "$DLG/cmds" "$DLG/cmd_calls" "$DLG/fail_at" "$DLG/chatty"
  mkdir -p "$DLG/steps" "$DLG/log"
  : > "$DLG/cmds"
  STEP=0
}
new_run

# step TITLE ACTION [VALUE]   TITLE is exact, re:REGEX, or * (anything but Error)
# Actions: pick TAG | add | create | system (the buttons of a list) | check "+tag -tag -*" | fill "Label=value"... | type TEXT |
#          ok | yes | no | cancel | esc | escq (Esc, on a yes/no dialog only)
step() {
  STEP=$((STEP + 1))
  mkdir -p "$DLG/steps/$STEP"
  printf '%s' "$1" > "$DLG/steps/$STEP/title"
  printf '%s' "$2" > "$DLG/steps/$STEP/action"
  printf '%s' "${3-}" > "$DLG/steps/$STEP/value"
}
# like step, but skipped when the next dialog is a different one
opt() {
  step "$@"
  : > "$DLG/steps/$STEP/opt"
}
fill() { # fill TITLE Label=value...
  local t=$1
  shift
  step "$t" fill "$(printf '%s\n' "$@")"
}

t_new() { printf ' New user %s ' "$1"; }
new_groups() { # new_groups NAME CHANGES: tick groups on the settings screen
  step "$(t_new "$1")" pick "Additional groups"
  step " Groups for $1 " check "$2"
}
t_user() { # t_user NAME -> title of the user screen, from the current accounts
  printf ' %s (UID %s, group %s) ' "$1" "$(id -u "$1")" "$(id -gn "$1")"
}
t_group() { printf ' %s (GID %s) ' "$1" "$(getent group "$1" | cut -d: -f3)"; }

go_users()     { step "$T_MAIN" pick Users; }
leave_users()  { step "$T_USERS" cancel; step "$T_MAIN" cancel; }
open_user()    { go_users; step "$T_USERS" pick "$1"; }
close_user()   { step "$(t_user "${1-alice}")" cancel; leave_users; }
go_groups()    { step "$T_MAIN" pick Groups; }
leave_groups() { step "$T_GROUPS" cancel; step "$T_MAIN" cancel; }
open_group()   { go_groups; step "$T_GROUPS" pick "$1"; }
close_group()  { step "$(t_group "$1")" cancel; leave_groups; }

run_luser() {
  local rc=0
  PATH="$DLG/stubs:$DLG/bin:$PATH" timeout -k 2 20 bash "$LUSER" </dev/null \
    >/tmp/luser.out 2>/tmp/luser.err || rc=$?
  [ "$rc" -ne 124 ] && [ "$rc" -ne 137 ] || fail "luser timed out"
  check_run
}

check_run() {
  if [ -s "$DLG/problems" ]; then
    fail "dialog script: $(cat "$DLG/problems")"
  fi
  local pos=0 i
  [ -f "$DLG/pos" ] && pos=$(cat "$DLG/pos")
  for ((i = pos + 1; i <= STEP; i++)); do
    [ -e "$DLG/steps/$i/opt" ] \
      || fail "luser ended after step $pos; step $i ($(cat "$DLG/steps/$i/title")) was never shown"
  done
}

# ---------------------------------------------------------------- assertions
CASE=""
fail() {
  echo "FAIL${CASE:+ [$CASE]}: $*"
  local n
  echo "--- dialogs shown (last 12)"
  for n in $(ls "$DLG/log" 2>/dev/null | sort -n | tail -n 12); do
    echo "  $n: $(cat "$DLG/log/$n/type") title='$(cat "$DLG/log/$n/title")' text='$(head -c 250 "$DLG/log/$n/norm")' items='$(cut -f1 "$DLG/log/$n/items" | head -n 8 | tr '\n' ' ')'"
  done
  if [ -s "$DLG/cmds" ]; then
    echo "--- commands run"
    cat "$DLG/cmds"
  fi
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
assert_lacks() { # assert_lacks HAYSTACK NEEDLE WHAT
  case "$1" in
    *"$2"*) fail "$3
  must not contain: $(printf '%q' "$2")
  actual:           $(printf '%q' "$1")" ;;
  esac
}

# Dialogs are addressed by the step number that answered them.
dlg() { # dlg STEP FIELD
  [ -f "$DLG/steps/$1/call" ] || fail "step $1 was not shown"
  cat "$DLG/log/$(cat "$DLG/steps/$1/call")/$2"
}
tags()   { dlg "$1" items | cut -f1; }
row()    { dlg "$1" items | T=$2 awk -F'\t' '$1 == ENVIRON["T"] { print $2 }'; }
assert_tags() { # assert_tags STEP TAG...: exactly these, in this order
  local at=$1
  shift
  assert_eq "$(tags "$at")" "$(printf '%s\n' "$@")" "rows of dialog at step $at"
}
assert_menu() { # assert_menu STEP TITLE TAG...
  local at=$1 title=$2 cancel=Back
  shift 2
  [ "$title" != "$T_MAIN" ] || cancel=Exit
  assert_eq "$(dlg "$at" title)" "$title" "menu title (step $at)"
  assert_eq "$(dlg "$at" type)" menu "dialog type (step $at)"
  assert_eq "$(dlg "$at" ok-label)" Open "OK button of '$title'"
  assert_eq "$(dlg "$at" cancel-label)" "$cancel" "cancel button of '$title'"
  assert_tags "$at" "$@"
}
assert_row() { # assert_row STEP TAG TEXT (spaces collapsed)
  dlg "$1" items | cut -f1 | grep -qxF -e "$2" || fail "dialog at step $1 has no row '$2'"
  assert_eq "$(row "$1" "$2")" "$3" "text of row '$2' (step $1)"
}
assert_list() { # assert_list STEP TITLE HEADER SYSTEM-BUTTON TAG...: a user or group list
  local at=$1 title=$2 header=$3 system=$4
  shift 4
  assert_menu "$at" "$title" "$@"
  assert_eq "$(dlg "$at" norm)" "$header" "header of '$title' (step $at)"
  assert_eq "$(dlg "$at" extra-label)" Add "extra button of '$title'"
  assert_eq "$(dlg "$at" help-label)" "$system" "help button of '$title'"
}
checks() { dlg "$1" items | awk -F'\t' '{ print $1 ":" $3 }'; }
assert_checks() { # assert_checks STEP "tag:on|off"...
  local at=$1
  shift
  assert_eq "$(checks "$at")" "$(printf '%s\n' "$@")" "checklist at step $at"
}
ticked() { dlg "$1" items | awk -F'\t' '$3 == "on" { print $1 }' | tr '\n' ' '; }
assert_cursor() { assert_eq "$(dlg "$1" default-item)" "$2" "cursor (--default-item) at step $1"; }
assert_fields() { # assert_fields STEP LABEL...: exactly these fields, in this order
  local at=$1
  shift
  assert_eq "$(dlg "$at" fields | cut -f1)" "$(printf '%s\n' "$@")" "form fields at step $at"
}
assert_field() { # assert_field STEP LABEL VALUE (the value filled in)
  dlg "$1" fields | cut -f1 | grep -qxF -e "$2" || fail "form at step $1 has no field '$2'"
  assert_eq "$(dlg "$1" fields | T=$2 awk -F'\t' '$1 == ENVIRON["T"] { print $2 }')" "$3" \
    "value of field '$2' (step $1)"
}
assert_line() { # assert_line STEP LINE: one whole line of the dialog text
  dlg "$1" lines | grep -qxF -e "$2" || fail "dialog at step $1 has no line: $2
  lines: $(dlg "$1" lines)"
}
assert_text() { assert_contains "$(dlg "$1" norm)" "$2" "text of dialog at step $1"; }
assert_no_text() { assert_lacks "$(dlg "$1" norm)" "$2" "text of dialog at step $1"; }
assert_error() { # assert_error STEP MESSAGE
  assert_eq "$(dlg "$1" type)" msgbox "error dialog type (step $1)"
  assert_eq "$(dlg "$1" title)" "$T_ERR" "error title (step $1)"
  assert_eq "$(dlg "$1" norm)" "$2" "error message (step $1)"
}
assert_no_secret() { # assert_no_secret TEXT: in no argument of any dialog of this run
  local f
  for f in "$DLG"/log/*/args; do
    [ -e "$f" ] || continue
    ! grep -qF -e "$1" "$f" || fail "password found in the arguments of dialog $f"
  done
}
cmds() { cat "$DLG/cmds"; }
assert_cmds() { # assert_cmds LINE...: exactly the account changing commands run
  assert_eq "$(cmds)" "$(printf '%s\n' "$@")" "commands run"
}
assert_no_cmds() { assert_eq "$(cmds)" "" "no account command must run"; }
# Every account command of this run was listed, one per line and quoted as
# printf %q does, in the summary shown right before it ran.
assert_summarised() {
  local i=0 line want call log
  [ -s "$DLG/cmds" ] || fail "no account command ran"
  while IFS= read -r line; do
    i=$((i + 1))
    call=$(sed -n "${i}p" "$DLG/cmd_calls")
    log=$DLG/log/$call
    [ "$call" -gt 0 ] && [ "$(cat "$log/type")" = yesno ] && [ "$(cat "$log/title")" != " Move the files? " ] \
      || fail "no summary right before the command: $line"
    case $line in
      chpasswd|'chpasswd '*|'passwd '[!-]*|'passwd --stdin '*|'usermod -p '*|'usermod '*' -p '*) want='Set the password' ;;
      *) want=$line ;;
    esac
    grep -qxF -e "$want" "$log/lines" || fail "command missing from the summary: $want
  summary lines:
$(cat "$log/lines")"
  done < "$DLG/cmds"
}

# ---------------------------------------------------------------- accounts
pw()     { getent passwd "$1" | cut -d: -f"$2"; }   # 3 uid, 4 gid, 5 gecos, 6 home, 7 shell
sh_()    { getent shadow "$1" | cut -d: -f"$2"; }   # 2 password, 8 expiry
gr()     { getent group "$1" | cut -d: -f"$2"; }    # 3 gid, 4 members
supp()   { # supplementary groups, sorted, comma separated
  awk -F: -v u="$1" '{ n = split($4, m, ","); for (i = 1; i <= n; i++) if (m[i] == u) print $1 }' /etc/group \
    | sort | tr '\n' ',' | sed 's/,$//'
}
members() { gr "$1" 4 | tr ',' '\n' | sed '/^$/d' | sort | tr '\n' ',' | sed 's/,$//'; }
assert_no_user() { ! getent passwd "$1" >/dev/null || fail "user $1 must not exist"; }
assert_no_group() { ! getent group "$1" >/dev/null || fail "group $1 must not exist"; }
assert_password() { # assert_password USER PASSWORD
  local h
  h=$(sh_ "$1" 2)
  perl -e 'exit((crypt($ARGV[0], $ARGV[1]) // "") eq $ARGV[1] ? 0 : 1)' -- "$2" "$h" \
    || fail "password of $1 is not the one typed (shadow: $h)"
}
set_password() { echo "$1:$2" | chpasswd; }
genkey() { # genkey NAME -> prints one public key line
  ssh-keygen -q -t ed25519 -N '' -C "$1" -f "/tmp/key-$1"
  cat "/tmp/key-$1.pub"
}
put_keys() { # put_keys USER LINE...
  local u=$1 d
  shift
  d=$(pw "$u" 6)/.ssh
  mkdir -p "$d"
  printf '%s\n' "$@" > "$d/authorized_keys"
  chmod 700 "$d"
  chmod 600 "$d/authorized_keys"
  chown -R "$u:$(id -gn "$u")" "$d"
}

snapshot() { # accounts and the files they own
  cat /etc/passwd /etc/group /etc/shadow /etc/gshadow
  find /home /srv /var/mail -printf '%p %y %m %U:%G %s %l\n' | sort
}
save_state() {
  rm -rf /tmp/base
  mkdir -p /tmp/base/etc /tmp/base/var
  cp -a /etc/passwd /etc/group /etc/shadow /etc/gshadow /etc/subuid /etc/subgid /tmp/base/etc/
  cp -a /home /srv /tmp/base/
  cp -a /var/mail /tmp/base/var/
}
restore_state() {
  cp -a /tmp/base/etc/. /etc/
  rm -rf /home /srv /var/mail
  cp -a /tmp/base/home /tmp/base/srv /
  cp -a /tmp/base/var/mail /var/
}
pass() { echo "PASS"; }
