#!/bin/bash
#
# Tests for the user and group lists of prog/luser in the real dialog: the
# header has to stand above the columns, and the buttons have to work.
#
#   bash tests/acceptance/run.sh tests/luser-lists.sh

export LANG=C.UTF-8
mkdir -p /etc/lunar /tmp/work
cat > /etc/lunar/config <<'C'
TAB_ENTER_IFS=$'\t\n'
temp_create() { local p ; p=$(mktemp /tmp/work/XXXXXX) && eval "$1=\$p" ; }
temp_destroy() { rm -f "$1" ; }
C

FAILED=0
COUNT=0
is() {
  COUNT=$((COUNT + 1))
  if [ "$2" != "$3" ] ; then
    FAILED=$((FAILED + 1))
    printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3"
    cat /tmp/work/screen
  fi
}

# Every screen has a tmux server of its own. A new server can't start while an
# old one with the same name is still shutting down.
SCREEN=0
tmux() { command tmux -L "screen$SCREEN" "$@" ; }

# start COLUMNS: open the main menu on a new screen of that width
start() {
  tmux kill-server 2> /dev/null
  SCREEN=$((SCREEN + 1))
  tmux new-session -d -x $1 -y 24 "bash /src/prog/luser"
  tmux set -g escape-time 0
  waitfor "Select an Option"
}
waitfor() {
  local n
  for (( n=0 ; n<100 ; n++ )) ; do
    tmux capture-pane -p > /tmp/work/screen
    grep -qF -- "$1" /tmp/work/screen && return
    sleep 0.05
  done
}
press() { # press KEY... TEXT: press the keys and wait for the text
  tmux send-keys "${@:1:$#-1}"
  waitfor "${@: -1}"
}
# column LINE-TEXT TEXT: where TEXT starts in the first line with LINE-TEXT
column() {
  local line
  line=$(grep -m 1 -F -- "$1" /tmp/work/screen)
  [[ "$line" == *"$2"* ]] || { echo "no $2" ; return ; }
  line="${line%%"$2"*}"
  echo ${#line}
}
# aligned NAME HEADER-LINE ROW-LINE [HEADER CELL...]
aligned() {
  local name="$1" head="$2" row="$3"
  shift 3
  while [ $# -gt 0 ] ; do
    is "$name: $1 above $2" "$(column "$head" "$1")" "$(column "$row" "$2")"
    shift 2
  done
}
users() {
  aligned "$1" "Full name" "Ann Example" "User" "ann" "Full name" "Ann Example" \
          "Groups" "audio" "Login / SSH keys" "disabled"
}

useradd -m -c "Ann Example" -G audio ann
usermod -L -e 1 ann
groupadd qa ; gpasswd -M ann qa > /dev/null
for w in 80 81 90 100 132 ; do
  start $w
  press Enter "Login / SSH" ; users "users, $w columns"
done

start 80
press Enter "Show system"
press Tab Tab Tab Enter "Hide system" ; users "system accounts"
is "users: cursor kept" "yes" "$(grep -q 'Hide system' /tmp/work/screen && echo yes)"
press Tab Enter "System user"
is "users: Add asks" "yes" "$(grep -q 'System user' /tmp/work/screen && echo yes)"
press Enter "Repeat password"
is "users: Add opens the form" "yes" "$(grep -q 'Repeat password' /tmp/work/screen && echo yes)"

# The settings of a new user: Enter changes a row, Tab Enter creates
tmux send-keys z o e Enter ; waitfor "New user zoe"
is "settings: home" "yes" "$(grep -q 'create /home/zoe' /tmp/work/screen && echo yes)"
press Enter "don't create"
is "settings: Enter changes a row" "yes" "$(grep -q "don't create" /tmp/work/screen && echo yes)"
press Down Down Enter "Groups for zoe"
is "settings: groups open" "yes" "$(grep -q 'Groups for zoe' /tmp/work/screen && echo yes)"
press Escape "New user zoe"
press Down Enter "yes, with password"
is "settings: sudo" "yes" "$(grep -q 'yes, with password' /tmp/work/screen && echo yes)"
cp /tmp/work/screen /tmp/work/settings
press Tab Enter "Create user zoe?"
is "settings: Create shows the summary" "yes" "$(grep -q 'useradd -M -U' /tmp/work/screen && echo yes)"

# A long name takes room from the last column
useradd -m -c "Bob Long" abcdefghijklmnopqrstuvwxy
for w in 80 100 ; do
  start $w
  press Enter "Full name"
  aligned "long name, $w columns" "Full name" "Ann Example" "User" "ann" "Full name" "Ann Example" "Groups" "audio"
done
userdel -r abcdefghijklmnopqrstuvwxy 2> /dev/null

# A status that does not fit
useradd -m -c "Cy Long" cy
mkdir /home/cy/.ssh
printf 'bad\nbad\n' | tee /home/cy/.ssh/authorized_keys > /home/cy/.ssh/authorized_keys2
chown -R cy: /home/cy/.ssh
for w in 80 100 ; do
  start $w
  press Enter "Full name"
  users "long status, $w columns"
  is "long status, $w columns: shown" "yes" "$(grep -q '0 SSH keys, 2 invalid' /tmp/work/screen && echo yes)"
done
userdel -r cy 2> /dev/null

# Names shorter than the header
groupmod -n an ann
for w in 80 100 ; do
  start $w
  press Down Enter "Members"
  aligned "groups, $w columns" "Members" "qa " "Group" "qa" "Members" "ann"
done
press End Enter "GID"
is "groups: short name opens" "yes" "$(grep -q ' qa (GID' /tmp/work/screen && echo yes)"
tmux kill-server

echo "$((COUNT - FAILED)) of $COUNT passed"
[ $FAILED == 0 ]
