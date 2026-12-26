#!/bin/bash
#
# Tests for the user and group functions in prog/luser. They need root
# and change real accounts, so run them in a container:
#
#   bash tests/acceptance/run.sh tests/luser-accounts.sh

export SHELL=/bin/bash

for u in alice bob al carol dora erin frank ; do
  useradd -m -s /bin/bash $u
done
for g in wheel devs ops ; do groupadd $g ; done
gpasswd -M alice devs > /dev/null

mkdir -p /etc/lunar /tmp/work
cat > /etc/lunar/config <<'C'
TAB_ENTER_IFS=$'\t\n'
temp_create() { local p ; p=$(mktemp /tmp/work/XXXXXX) && eval "$1=\$p" ; }
temp_destroy() { rm -f "$1" ; }
C
. /src/prog/luser

FAILED=0
COUNT=0
is() {
  COUNT=$((COUNT + 1))
  if [ "$2" != "$3" ] ; then
    FAILED=$((FAILED + 1))
    printf 'FAIL: %s\n  expected: %q\n  actual:   %q\n' "$1" "$2" "$3"
  fi
}

# Stands in for dialog. Each question takes the next line of the answers
# file: NO cancels, anything else is printed. Message and text boxes take
# no answer. All arguments are logged.
fake_dialog() {
  local arg answer asks=1
  printf '%s\n' "$@" >> /tmp/dialog.log
  for arg in "$@" ; do
    case "$arg" in
      --msgbox|--textbox) asks=0 ;;
      --and-widget)       asks=1 ;;
    esac
  done
  [ $asks == 0 ] && return 0
  [ -s /tmp/answers ] || return 1
  answer=$(head -n 1 /tmp/answers)
  sed -i 1d /tmp/answers
  [ "$answer" == "NO" ] && return 1
  [ "$answer" == "YES" ] || printf '%s' "$answer"
}
DIALOG=fake_dialog

answers() { printf '%s\n' "$@" > /tmp/answers ; : > /tmp/dialog.log ; }
shown()   { grep -qF -- "$1" /tmp/dialog.log && echo yes || echo no ; }
gid()     { getent group "$1" | cut -d: -f3 ; }
members() { getent group "$1" | cut -d: -f4 ; }
field()   { getent passwd "$1" | cut -d: -f"$2" ; }
exists()  { [ -e "$1" ] && echo yes || echo no ; }
user()    { getent passwd "$1" > /dev/null && echo yes || echo no ; }

##### a user's groups

answers GROUPS " $(gid wheel) " YES NO
edit_user_data "$(id -u alice)"
is "groups: alice joins wheel only" "alice wheel" "$(id -Gn alice)"
answers GROUPS " $(gid ops) " YES NO
edit_user_data "$(id -u bob)"
is "groups: nothing carried over from alice" "bob ops" "$(id -Gn bob)"
answers GROUPS "" YES NO
edit_user_data "$(id -u bob)"
is "groups: none selected" "bob" "$(id -Gn bob)"

##### a group's members

gpasswd -M alice devs > /dev/null
is "members: only exact names are ticked" "alice" \
   "$(list_users_in_group "$(gid devs)" | paste - - - | awk '$3 == "on" { print $2 }')"
answers NO YES
edit_group_data "$(gid devs)"
is "members: cancel changes nothing" "alice" "$(members devs)"
is "members: cancel runs no command" "YES" "$(cat /tmp/answers)"
answers " $(id -u carol) " YES
edit_group_data "$(gid ops)"
answers " $(id -u bob) " YES
edit_group_data "$(gid devs)"
is "members: set" "carol" "$(members ops)"
is "members: nothing carried over" "bob" "$(members devs)"
answers "" YES
edit_group_data "$(gid devs)"
is "members: emptied on purpose" "" "$(members devs)"

##### typed text is never run

answers FULLNAME 'Bob "B" $(touch /tmp/ran) ; touch /tmp/ran' YES NO
edit_user_data "$(id -u bob)"
is "full name: kept as typed" 'Bob "B" $(touch /tmp/ran) ; touch /tmp/ran' "$(field bob 5 | cut -d, -f1)"
is "full name: not run" "no" "$(exists /tmp/ran)"

##### password

answers secret secret
set_user_password nosuchuser
is "password: failure returned" "1" "$?"
is "password: failure shown" "yes" "$(shown "nosuchuser")"
is "password: error box" "yes" "$(shown " Error setting password ")"
answers secret other secret secret
set_user_password bob
is "password: set after a mismatch" "0 P" "$? $(passwd -S bob | cut -d' ' -f2)"
answers PASSWORD Empty YES NO
edit_user_data "$(id -u bob)"
is "password: emptied" "x" "$(getent shadow bob | cut -d: -f2)"

##### home directory

for bad in "" "relative/dir" "/a:b" ; do
  answers HOME "$bad" YES YES YES YES
  edit_user_data "$(id -u bob)"
  is "home '$bad': unchanged" "/home/bob" "$(field bob 6)"
  is "home '$bad': error shown" "yes" "$(shown " Error setting home directory ")"
done
answers HOME "/srv/bob b" YES YES YES NO
edit_user_data "$(id -u bob)"
is "home: moved" "/srv/bob b yes no" "$(field bob 6) $(exists "/srv/bob b/.bashrc") $(exists /home/bob)"
answers HOME "/nodir/x/bob" YES YES YES NO
edit_user_data "$(id -u bob)"
is "home: kept when the move fails" "/srv/bob b" "$(field bob 6)"
answers HOME "/srv/new/bob" NO YES YES YES NO
edit_user_data "$(id -u bob)"
is "home: new directory" "/srv/new/bob bob:bob" "$(field bob 6) $(stat -c %U:%G /srv/new/bob)"

##### shell

answers SHELL "[custom]" /no/such NO
edit_user_data "$(id -u bob)"
is "shell: invalid one is reported" "yes" "$(shown "The shell /no/such is not valid")"
is "shell: invalid one runs no command" "no" "$(shown " About to execute command ")"
answers SHELL "[none]" YES NO
edit_user_data "$(id -u bob)"
is "shell: none" "" "$(field bob 7)"

##### add

answers Normal dave " [new] " newgrp S /srv/dave YES YES NO
add_user_menu
is "add: new group is used with a custom home" "newgrp /srv/dave" "$(id -gn dave) $(field dave 6)"
answers Normal gina " [new] " gina C YES YES NO
add_user_menu
is "add: normal" "gina /home/gina /bin/bash yes" \
   "$(id -gn gina) $(field gina 6) $(field gina 7) $(exists /home/gina/.bashrc)"
answers Privilidged svc " [new] " svc O YES YES NO
add_user_menu
is "add: low ids" "yes" "$([ "$(id -u svc)" -lt 100 ] && [ "$(id -g svc)" -lt 100 ] && echo yes)"
answers Normal hank " [new] " hank C NO YES YES
add_user_menu
is "add: stops when the group is declined" "no" "$(user hank)"
answers Normal 'bad name' " $(gid ops) " C YES YES
add_user_menu
is "add: no editor after a failure" "YES" "$(cat /tmp/answers)"
answers Normal ivan " $(gid ops) " S relative YES YES
add_user_menu
is "add: relative home refused" "no" "$(user ivan)"
answers Privilidged low YES
add_group_menu
answers Normal high YES
add_group_menu
is "add group: normal after low id" "yes" "$([ "$(gid low)" -lt 100 ] && [ "$(gid high)" -ge 1000 ] && echo yes)"

##### delete

touch /srv/victim "/home/dora/with space" '/home/dora/*'
mkdir -p $'/home/dora/x\n/srv' /srv/linked
touch $'/home/dora/x\n/srv/victim' /srv/linked/file
ln -s /srv/linked /home/dora/link
chown -Rh dora /home/dora
answers Home-owned YES NO
del_user_submenu "$(id -u dora)"
is "delete: declined at the end keeps everything" "yes yes" "$(user dora) $(exists "/home/dora/with space")"
answers Home-owned NO YES
del_user_submenu "$(id -u dora)"
is "delete: declined at the list" "yes yes" "$(user dora) $(exists /home/dora/.bashrc)"
answers Home-owned YES YES
del_user_submenu "$(id -u dora)"
is "delete: user and files" "no no" "$(user dora) $(exists /home/dora)"
is "delete: newline in a name can't reach other files" "yes" "$(exists /srv/victim)"
is "delete: link target kept" "yes" "$(exists /srv/linked/file)"

touch /srv/erin-file ; chown erin /srv/erin-file
answers Full YES YES
del_user_submenu "$(id -u erin)"
is "delete full: user and files" "no no no" "$(user erin) $(exists /home/erin) $(exists /srv/erin-file)"

answers Home-owned YES YES
userdel() { return 8 ; }
del_user_submenu "$(id -u frank)"
unset -f userdel
is "delete: files kept when userdel fails" "yes" "$(exists /home/frank/.bashrc)"

is "no temp files left" "" "$(ls /tmp/work)"

echo "$((COUNT - FAILED)) of $COUNT passed"
[ $FAILED -eq 0 ]
