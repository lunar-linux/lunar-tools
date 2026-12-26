#!/bin/bash
#
# Tests for the user and group functions in prog/luser. They need root
# and change real accounts, so run them in a container:
#
#   bash tests/acceptance/run.sh tests/luser-accounts.sh

export SHELL=/bin/bash

for u in alice bob al carol ; do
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
  [ "$answer" == "YES" ] || printf '%b' "$answer"
}
DIALOG=fake_dialog

answers() { printf '%s\n' "$@" > /tmp/answers ; : > /tmp/dialog.log ; }
shown()   { grep -qF -- "$1" /tmp/dialog.log && echo yes || echo no ; }
gid()     { getent group "$1" | cut -d: -f3 ; }
members() { getent group "$1" | cut -d: -f4 ; }
field()   { getent passwd "$1" | cut -d: -f"$2" ; }
exists()  { [ -e "$1" ] && echo yes || echo no ; }
user()    { getent passwd "$1" > /dev/null && echo yes || echo no ; }

load_ranges

##### /etc/login.defs

is "login.defs: missing value" "77" "$(login_defs NO_SUCH_NAME 77)"
is "ranges: from the file" "1000 60000 1000 60000" "$UID_MIN $UID_MAX $GID_MIN $GID_MAX"
range() { is_system_user "$1" && echo system || echo normal ; }
is "ranges: boundaries" "normal system normal normal system" \
   "$(range 0) $(range 999) $(range 1000) $(range 60000) $(range 60001)"

##### password and login state

state() { load_login_state "$1" "$2" ; echo "$U_PASSWORD, $U_LOGIN" ; }
today=$((EPOCHSECONDS / 86400))
H='$y$j9T$abc$def'
is "state: hash"            "set, enabled"                              "$(state "a:$H:1:0:9:7:::")"
is "state: expires tomorrow" "set, enabled"                             "$(state "a:$H:1:0:9:7::$((today + 1)):")"
is "state: expires today"   "set, disabled"                             "$(state "a:$H:1:0:9:7::$today:")"
is "state: locked"          "locked, password locked, SSH keys work"    "$(state "a:!$H:1:0:9:7:::")"
is "state: locked, expired" "locked, disabled"                          "$(state "a:!$H:1:0:9:7::1:")"
is "state: old DES hash"    "set, enabled"                              "$(state "a:ab0123456789.:1:0:9:7:::")"
is "state: empty"           "empty, enabled"                            "$(state "a::1:0:9:7:::")"
is "state: no shadow entry" "none, only SSH keys"                       "$(state "" x)"
for field in '!' '!!' '*' '!*' 'x' '!x' '*LK*' ; do
  is "state: $field"        "none, only SSH keys"                       "$(state "a:$field:1:0:9:7:::")"
done

##### reading a user

usermod -c 'Alice Smith,12,,555,x' alice
usermod -G wheel,devs alice
load_user alice
is "user: parts" "Alice Smith|12||555|x|alice|/home/alice" \
   "$U_FULLNAME|$U_ROOM|$U_WORKPHONE|$U_HOMEPHONE|$U_OTHER|$U_GROUP|$U_HOME"
is "user: groups without the primary one" "devs,wheel" "$(join_comma "${U_GROUPS[@]}")"
load_user nosuchuser
is "user: unknown" "1" "$?"
is "gecos: empty fields kept"     "A,,,5"  "$(make_gecos A '' '' 5 '')"
is "gecos: trailing ones dropped" "A"      "$(make_gecos A '' '' '' '')"
is "gecos: all empty"             ""       "$(make_gecos '' '' '' '' '')"
is "gecos: no full name"          ",1"     "$(make_gecos '' 1 '' '' '')"

##### validation

try() { ERROR="" ; "$@" && echo ok || echo "$ERROR" ; }
A32=$(printf 'a%.0s' {1..32})
BADNAME="Not a valid username. Use at most 32 lowercase letters, digits, - and _, starting with a letter or _."
for name in _a-1 z "$A32" ; do is "name: $name" "ok" "$(try check_username "$name")" ; done
for name in Bad 1abc 'a b' -x "a$A32" 'a:b' $'a\nb' 'å' 'a$' ; do
  is "name: $name" "$BADNAME" "$(try check_username "$name")"
done
is "name: empty"       "The username can't be empty."         "$(try check_username "")"
is "name: user exists" "User alice already exists."           "$(try check_username alice)"
is "name: group exists" "A group named wheel already exists." "$(try check_username wheel)"
is "group: exists"     "Group wheel already exists."          "$(try check_groupname wheel)"
is "shell: directory"  "The shell /tmp is not valid."         "$(try check_shell /tmp)"
is "shell: not executable" "The shell /etc/passwd is not valid." "$(try check_shell /etc/passwd)"
is "shell: ok"         "ok"                                   "$(try check_shell /bin/sh)"

##### tasks

answers
task_new
task_add touch "/tmp/a b" '/tmp/$(id)' '/tmp/*'
task_add true ""
is "task: shown quoted" 'touch /tmp/a\ b /tmp/\$\(id\) /tmp/\*'" true ''" "$(join_comma "${TASK_TEXTS[@]}" | sed "s/,true/ true/")"
task_run
is "task: arguments kept" "0 2 yes yes yes" "$? $TASK_DONE $(exists "/tmp/a b") $(exists '/tmp/$(id)') $(exists '/tmp/*')"
is "task: nothing shown on success" "" "$(cat /tmp/dialog.log)"
task_new
task_add true one
task_add ls /no/such/file
task_add touch /tmp/not-reached
task_run
is "task: stops at a failure" "1 1 no" "$? $TASK_DONE $(exists /tmp/not-reached)"
is "task: error" "yes yes yes" "$(shown "ls /no/such/file") $(shown "No such file") $(shown "Already done:")"
answers
task_new
task_add_password bob 'a:b "c" \n %s $x'
task_run
is "password: not in any dialog" "no" "$(shown 'a:b')"
is "password: kept as typed" "yes" "$(perl -e '$h = (getpwnam("bob"))[1]; print crypt($ARGV[0], $h) eq $h ? "yes" : "no"' 'a:b "c" \n %s $x')"
is "password: forgotten afterwards" "" "$TASK_PASSWORD"

##### text that looks like a dialog option

usermod -c '--help' bob
answers NO
edit_user bob > /dev/null
escaped() { dialog_escape "$1" ; printf '[%s]' "${ESCAPED[@]}" ; }
is "dash: escape" "[a][][--][-x][--][--clear][--help ][--version ]" \
   "$(escaped a)$(escaped "")$(escaped -x)$(escaped --clear)$(escaped --help)$(escaped --version)"
is "dash: menu item escaped" "-- --help, /home/bob" "$(grep -A 2 -x -e Details /tmp/dialog.log | tail -n 2 | paste -s -d ' ')"
load_user bob
answers NO
edit_user_details
is "dash: form value escaped" "--help " "$(grep -x -e '--help *' /tmp/dialog.log)"
answers 'bob\n--help \n/home/bob' YES
edit_user_details
is "dash: the added space is no change" "YES" "$(cat /tmp/answers)"
list_users no
is "list: dash name" "--help--" "$(for (( n=0 ; n<${#USER_ROWS[@]} ; n+=2 )) ; do [ "${USER_ROWS[n]}" == bob ] && echo ${USER_ROWS[n+1]} | tr -d ' ' ; done)"

##### nothing carries over between users or groups

answers wheel YES
load_user alice ; edit_user_groups
is "groups: alice in wheel only" "alice wheel" "$(id -Gn alice)"
answers ops YES
load_user bob ; edit_user_groups
is "groups: bob in ops only" "bob ops" "$(id -Gn bob)"
gpasswd -M alice devs > /dev/null
answers NO YES
load_group devs ; edit_group_members
is "members: cancel changes nothing" "alice YES" "$(members devs) $(cat /tmp/answers)"
is "members: al is not ticked" "off" "$(grep -A 2 -x al /tmp/dialog.log | tail -n 1)"
answers carol YES
load_group ops ; edit_group_members
answers 'bob\nal' YES
load_group devs ; edit_group_members
is "members: ops" "carol" "$(members ops)"
is "members: devs" "al,bob" "$(members devs)"

sed -i 's/^ops:.*/&,olduser/' /etc/group
load_group ops
is "members: missing accounts apart" "carol olduser" "$(join_comma "${G_MEMBERS[@]}") $(join_comma "${G_MISSING[@]}")"
answers 'bob\ncarol' YES
edit_group_members
is "members: missing account named" "yes bob,carol" "$(shown "Removed, no such user: olduser") $(members ops)"

##### renaming

answers 'alicia\nAlice Smith\n/home/alice' YES
load_user alice ; edit_user_details
is "rename: user, group and other info" "alicia alicia Alice Smith,12,,555,x" "$(id -un alicia) $(id -gn alicia) $(field alicia 5)"
usermod -g users bob
answers 'bobby\n--help\n/home/bob' YES
load_user bob ; edit_user_details
is "rename: shared group kept" "users yes" "$(id -gn bobby) $(getent group bob > /dev/null && echo yes)"

##### accounts that are easily mixed up

echo '1001::1900:1900:Digits:/home/1001:/bin/sh' >> /etc/passwd
echo '1002:x:1900:' >> /etc/group
load_user 1001
is "digits: the right account" "1001 1900 Digits" "$U_NAME $U_UID $U_FULLNAME"
is "no shadow entry: empty password in passwd" "empty, enabled" "$U_PASSWORD, $U_LOGIN"
answers 1002 YES
load_user carol ; edit_user_primary_group
is "digits: primary group by name" "1900" "$(id -g carol)"
is "full name -n" "-n" "$(make_gecos -n "" "" "" "")"

##### shared homes

useradd -o -u "$(id -u carol)" -d /home/carol -M carol2
useradd -m -d /home/alice/sub nested
own() { load_user "$1" ; own_home "$U_HOME" "$U_NAME" "$U_UID" && echo own || echo "no $HOME_USER" ; }
is "home: own"               "own"        "$(own nested)"
is "home: shared UID"        "no carol"   "$(own carol2)"
is "home: another one below" "no nested"  "$(own alicia)"
is "home: owned by root"     "no "        "$(own daemon)"
answers NO
load_user carol2 ; delete_user
is "delete: shared home not offered" "no yes" "$(shown "Delete home") $(shown "carol uses it too")"
answers 'carol2\n\n/home/new2' YES
load_user carol2 ; edit_user_details
is "move: shared home stays" "yes no /home/new2" "$(exists /home/carol) $(shown " Move the files? ") $(field carol2 6)"

##### reading keys from a user who doesn't cooperate

ssh_keys_user bobby
mkdir -p /home/bob/.ssh ; chown bobby /home/bob/.ssh
session() { cut -d' ' -f6 /proc/self/stat ; }
is "keys: own session" "yes" "$([ "$(ssh_keys_as_user cut -d' ' -f6 /proc/self/stat)" != "$(session)" ] && echo yes)"
is "keys: clean environment" "" "$(SECRET=1 ssh_keys_as_user env | grep SECRET)"
truncate -s 3G /home/bob/.ssh/authorized_keys
ssh_keys_read /tmp/keys.copy
is "keys: size limit" "1 $SK_FILE is larger than 1 MB." "$? $KEY_ERROR"
is "keys: not all copied" "yes" "$([ "$(stat -c %s /tmp/keys.copy)" -lt 2000000 ] && echo yes)"
for (( n=0 ; n<5000 ; n++ )) ; do echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAA k$n" ; done > /home/bob/.ssh/authorized_keys
SECONDS=0
is "keys: many lines" "5000 keys" "$(ssh_keys_summary bobby)"
is "keys: many lines are quick" "yes" "$([ $SECONDS -lt 10 ] && echo yes)"
( while sleep 0.05 ; do pkill -STOP -u bobby 2> /dev/null || kill -STOP $(grep -l "^Uid:.$(id -u bobby)" /proc/[0-9]*/status 2> /dev/null | cut -d/ -f3) 2> /dev/null ; done ) &
stopper=$!
cat > /usr/local/bin/dd <<'C'
#!/bin/sh
sleep 60
C
chmod 755 /usr/local/bin/dd ; hash -r
SECONDS=0
is "keys: stopped by the user" "unavailable" "$(ssh_keys_summary bobby)"
is "keys: stopped, but not for long" "yes" "$([ $SECONDS -lt 12 ] && echo yes)"
kill $stopper ; rm /usr/local/bin/dd ; hash -r

is "no temp files left" "" "$(ls /tmp/work)"

echo "$((COUNT - FAILED)) of $COUNT passed"
[ $FAILED -eq 0 ]
