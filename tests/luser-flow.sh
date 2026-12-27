#!/bin/bash
#
# Test for the whole life of a user in prog/luser: add, allow sudo, rename and
# delete, with real key presses in the real dialog. After each step it checks
# the screen and the system.
#
#   bash tests/acceptance/run.sh tests/luser-flow.sh

export LANG=C.UTF-8
unset SUDO_USER
mkdir -p /etc/lunar /tmp/work
cat > /etc/lunar/config <<'C'
TAB_ENTER_IFS=$'\t\n'
temp_create() { local p ; p=$(mktemp /tmp/work/XXXXXX) && eval "$1=\$p" ; }
temp_destroy() { rm -f "$1" ; }
C

COUNT=0
stop() {
  printf 'FAIL: %s\n' "$1"
  tmux capture-pane -p
  tmux kill-server
  exit 1
}
is() { # is NAME EXPECTED ACTUAL
  COUNT=$((COUNT + 1))
  [ "$2" == "$3" ] || stop "$1"$'\n'"  expected: $2"$'\n'"  actual:   $3"
}
# press TEXT KEY...: press the keys and wait until the screen shows the text
press() {
  local text="$1" n
  shift
  tmux send-keys "$@"
  COUNT=$((COUNT + 1))
  for (( n=0 ; n<200 ; n++ )) ; do
    tmux capture-pane -p | grep -qF -- "$text" && return
    sleep 0.05
  done
  stop "no \"$text\" after the keys: $*"
}
shows() { # shows NAME TEXT: the screen has a line with this text
  is "$1" "yes" "$(tmux capture-pane -p | tr -s ' ' | grep -qF -- "$2" && echo yes)"
}
down() { # down N: set DOWN to N times the key
  local n
  DOWN=()
  for (( n=0 ; n<$1 ; n++ )) ; do DOWN+=(Down) ; done
}
# try_sudo USER PASSWORD: print the user ID that a command gets through sudo
try_sudo() {
  su "$1" -s /bin/bash -c 'cd / ; sudo -k ; sudo -S -p "" id -u' <<< "$2" 2> /dev/null || echo "refused"
}
rules() { ls -A /etc/sudoers.d | grep luser ; }

tmux new-session -d -x 80 -y 24 "bash /src/prog/luser ; echo luser has ended ; sleep 60"
press "Select an Option"

# Add zoe, moving through the form with Tab
press "Full name"         Enter
press "Repeat password"   Tab Enter
shows "form: button"      "< Next >"
press "Additional groups" zoe Tab "Zoe Smith" Tab Tab Sekret-1 Tab Sekret-1 Enter
shows "settings: home"    "Home directory create /home/zoe"
shows "settings: group"   "Default group create zoe"
is "nothing created yet" "" "$(getent passwd zoe)"

# Tick the group audio
down 2
press "Groups for zoe"    "${DOWN[@]}" Enter
down $(($(getent group | cut -d: -f1 | grep -vx zoe | LC_ALL=C sort | grep -nx audio | cut -d: -f1) - 1))
press "[*] audio"         "${DOWN[@]}" Space
press "New user zoe"      Enter
shows "settings: audio"   "Additional groups audio"
press "yes, with password" Down Enter
press "Create user zoe?"  Tab Enter
# This command is wrapped
shows "summary: useradd"  "useradd -m -U -c Zoe\\ Smith -s /bin/bash"
shows "summary: groups"   "-G audio zoe"
shows "summary: sudo"     "Allow sudo with /etc/sudoers.d/luser-zoe"
press "zoe (UID"          Enter
shows "user: details"     "Zoe Smith, /home/zoe"
shows "user: sudo"        "Sudo yes, with password"
is "groups of zoe" "zoe audio" "$(id -Gn zoe)"
is "owner of the home" "zoe:zoe" "$(stat -c %U:%G /home/zoe)"
is "sudo with the password" "0" "$(try_sudo zoe Sekret-1)"
is "sudo with a wrong password" "refused" "$(try_sudo zoe wrong)"

# Turn sudo off and on again
down 7
press "Remove sudo from zoe?" "${DOWN[@]}" Enter
press "Sudo           no" Enter
is "sudo removed" "refused" "$(try_sudo zoe Sekret-1)"
press "Allow sudo for zoe?" Enter
press "yes, with password" Enter
is "sudo allowed again" "0" "$(try_sudo zoe Sekret-1)"

# Rename zoe to zara. The cursor starts before the old name.
press "Details for zoe"   Home Enter
press "Change zoe?"       DC DC DC zara Enter
shows "summary: rename"   "usermod -l zara zoe"
press "zara (UID"         Enter
is "old name is gone" "" "$(getent passwd zoe)"
is "groups of zara" "zara audio" "$(id -Gn zara)"
is "sudo rule moved" "luser-zara" "$(rules)"
is "sudo with the new name" "0" "$(try_sudo zara Sekret-1)"

# Delete zara with the home. No is preselected in the question.
press "Delete zara"       End Enter
press "Delete user zara?" Down Enter
press "Keep home"         Enter
is "Enter alone deletes nothing" "zara" "$(getent passwd zara | cut -d: -f1)"
press "Delete user zara?" Enter
press "Show system"       Tab Enter
is "zara is not in the list" "" "$(tmux capture-pane -p | grep zara)"
is "zara is deleted" "" "$(getent passwd zara)"
is "home is deleted" "" "$(ls -A /home)"
is "sudo rule is deleted" "" "$(rules)"

# Esc goes back, and out of luser
press "Select an Option"  Escape
press "luser has ended"   Escape
tmux kill-server
echo "$COUNT of $COUNT passed"
