#!/bin/bash
#
# Unit tests for the SSH key functions in prog/luser. They need root and
# real users, so run them in a container:
#
#   bash tests/acceptance/run.sh tests/luser-sshkeys.sh

export SHELL=/bin/bash

useradd -m -s /bin/bash alice
useradd -m -s /bin/bash bob
chmod 0755 /home/alice /home/bob

FAILED=0
COUNT=0

# is NAME EXPECTED ACTUAL
is() {
  COUNT=$((COUNT + 1))
  if [ "$2" != "$3" ] ; then
    FAILED=$((FAILED + 1))
    printf 'FAIL: %s\n  expected: %q\n  actual:   %q\n' "$1" "$2" "$3"
  fi
}

# error_of COMMAND...: print KEY_ERROR, or "ok" on success
error_of() {
  if "$@" ; then echo "ok" ; else echo "$KEY_ERROR" ; fi
}

mkdir -p /etc/lunar /tmp/keys
cat > /etc/lunar/config <<'C'
TAB_ENTER_IFS=$'\t\n'
TMPDIR=/tmp
temp_create() { local p ; p=$(mktemp -p "$TMPDIR" "lunar.$2.XXXXXX") && eval "$1=\$p" ; }
temp_destroy() { rm -f "$1" ; }
C
. /src/prog/luser

ssh-keygen -q -t ed25519 -N '' -C '' -f /tmp/keys/ed1
ssh-keygen -q -t ed25519 -N '' -C '' -f /tmp/keys/ed2
ssh-keygen -q -t rsa -b 2048 -N '' -C '' -f /tmp/keys/rsa1
for bits in 256 384 521 ; do
  ssh-keygen -q -t ecdsa -b $bits -N '' -C '' -f /tmp/keys/ec$bits
done
key() { cut -d' ' -f1,2 "/tmp/keys/$1.pub" ; }
ED1=$(key ed1) ED2=$(key ed2) RSA1=$(key rsa1)

##### parsing

parsed() {
  ssh_key_parse "$1"
  echo "$KEY_OPTIONS|$KEY_TYPE|${KEY_BLOB:0:4}|$KEY_COMMENT"
}
is "plain"            "|ssh-ed25519|AAAA|a"          "$(parsed "$ED1 a")"
is "no comment"       "|ssh-ed25519|AAAA|"           "$(parsed "$ED1")"
is "comment spaces"   "|ssh-ed25519|AAAA|a  b c"     "$(parsed "$ED1 a  b c")"
is "tabs"             "|ssh-ed25519|AAAA|a"          "$(parsed "$(printf '\t%s\ta' "${ED1/ /$'\t'}")")"
is "carriage return"  "|ssh-ed25519|AAAA|a"          "$(parsed "$ED1 a"$'\r')"
is "plain option"     "no-pty|ssh-ed25519|AAAA|a"    "$(parsed "no-pty $ED1 a")"
is "quoted option"    'command="a b",no-pty|ssh-ed25519|AAAA|x' "$(parsed "command=\"a b\",no-pty $ED1 x")"
is "escaped quote"    'command="echo \"a b\""|ssh-ed25519|AAAA|x' "$(parsed "command=\"echo \\\"a b\\\"\" $ED1 x")"
is "backslash"        'command="a\b c"|ssh-ed25519|AAAA|' "$(parsed "command=\"a\\b c\" $ED1")"
is "latin1 comment"   "|ssh-ed25519|AAAA|"$'\xe5'    "$(parsed "$ED1 "$'\xe5')"
is "key type in option" 'command="ssh-rsa AAAA"|ssh-ed25519|AAAA|' "$(parsed "command=\"ssh-rsa AAAA\" $ED1")"
is "unclosed quote"   "|||"                          "$(parsed "command=\"a b $ED1")"

##### validation

INVALID="Not a valid SSH public key."
for k in ed1 rsa1 ec256 ec384 ec521 ; do
  is "accept $k" "ok" "$(error_of ssh_key_check "$(key $k) c")"
done
sk_types() {
  # Structurally plausible hardware keys, good enough for the basic checks
  is "accept sk-ed25519" "ok" "$(error_of ssh_key_check "sk-ssh-ed25519@openssh.com $(ssh_key_prefix sk-ssh-ed25519@openssh.com)AAAA")"
  is "accept sk-ecdsa" "ok" "$(error_of ssh_key_check "sk-ecdsa-sha2-nistp256@openssh.com $(ssh_key_prefix sk-ecdsa-sha2-nistp256@openssh.com)AAAA")"
}
is "empty"        "No key entered." "$(error_of ssh_key_check "")"
is "blank"        "No key entered." "$(error_of ssh_key_check $' \t ')"
is "private"      "This is a private key. Paste the public key (.pub) instead." \
                  "$(error_of ssh_key_check "-----BEGIN OPENSSH PRIVATE KEY-----")"
is "dss"          "Unsupported key type: ssh-dss" "$(error_of ssh_key_check "ssh-dss AAAA x")"
is "dss options"  "Unsupported key type: ssh-dss" "$(error_of ssh_key_check "no-pty ssh-dss AAAA x")"
is "garbage"      "$INVALID" "$(error_of ssh_key_check "garbage")"
is "type only"    "$INVALID" "$(error_of ssh_key_check "ssh-ed25519")"
is "wrong type"   "$INVALID" "$(error_of ssh_key_check "ssh-rsa ${ED1#* }")"
is "bad base64"   "$INVALID" "$(error_of ssh_key_check "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5!")"
CUT="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ5D"
is "cut short"    "$INVALID" "$(error_of ssh_key_check "$CUT")"
ssh_key_check "$ED1 a"
is "fingerprint"  "$(ssh-keygen -l -f /tmp/keys/ed1.pub | cut -d' ' -f2)" "$(ssh_key_fingerprint)"

mv /usr/bin/ssh-keygen /usr/bin/ssh-keygen.off ; hash -r
is "no keygen: valid"      "ok"       "$(error_of ssh_key_check "$ED1 a")"
is "no keygen: cut short"  "ok"       "$(error_of ssh_key_check "$CUT")"
is "no keygen: wrong type" "$INVALID" "$(error_of ssh_key_check "ssh-rsa ${ED1#* }")"
is "no keygen: fingerprint" ""        "$(ssh_key_check "$ED1" ; ssh_key_fingerprint)"
sk_types
mv /usr/bin/ssh-keygen.off /usr/bin/ssh-keygen ; hash -r

##### labels

is "label"          "ssh-ed25519  a b"             "$(ssh_key_label "$ED1 a b")"
is "label bare"     "ssh-ed25519  (no comment)"    "$(ssh_key_label "$ED1")"
is "label options"  "ssh-ed25519  a  [options]"    "$(ssh_key_label "no-pty $ED1 a")"
is "label invalid"  "[invalid] 1234567890123456789012345678901234567890" \
                    "$(ssh_key_label " 1234567890123456789012345678901234567890xyz")"
is "label control"  "ssh-ed25519  a b"             "$(ssh_key_label "$ED1 a"$'\e'"b")"

##### paths, reading and counting

DIR=/home/alice/.ssh
FILE=$DIR/authorized_keys
OUT=/tmp/out

# reset [CONTENT]: alice owns a clean .ssh, with a file if CONTENT is given
reset() {
  rm -rf "$DIR"
  install -d -m 0700 -o alice -g alice "$DIR"
  if [ $# -gt 0 ] ; then
    printf "$1" > "$FILE"
    chown alice:alice "$FILE"
    chmod 0600 "$FILE"
  fi
}
LINK="is a symbolic link. Refusing to manage SSH keys through it."

ssh_keys_user alice
is "user by name" "alice $(id -u alice) $(id -g alice) /home/alice" "$SK_USER $SK_UID $SK_GID $SK_HOME"
ssh_keys_user "$(id -u bob)"
is "user by uid" "bob /home/bob/.ssh/authorized_keys" "$SK_USER $SK_FILE"
is "unknown user" "1" "$(ssh_keys_user nobody-here ; echo $?)"
ssh_keys_user alice

rm -rf $DIR           ; is "path: no .ssh"    "ok" "$(error_of ssh_keys_path_check)"
reset                 ; is "path: no file"    "ok" "$(error_of ssh_keys_path_check)"
reset ""              ; is "path: file"       "ok" "$(error_of ssh_keys_path_check)"
is "path: no home"    "Home directory /nope does not exist." "$(SK_HOME=/nope ; error_of ssh_keys_path_check)"
is "path: empty home" "Home directory  does not exist." "$(SK_HOME= ; error_of ssh_keys_path_check)"
rm -rf $DIR ; ln -s /root $DIR  ; is "path: .ssh link"  "$DIR $LINK" "$(error_of ssh_keys_path_check)"
rm -rf $DIR ; ln -s /none $DIR  ; is "path: .ssh dangling" "$DIR $LINK" "$(error_of ssh_keys_path_check)"
rm -rf $DIR ; touch $DIR        ; is "path: .ssh file"  "$DIR is not a directory." "$(error_of ssh_keys_path_check)"
reset ; ln -s /none $FILE       ; is "path: file link"  "$FILE $LINK" "$(error_of ssh_keys_path_check)"
reset ; mkfifo $FILE            ; is "path: fifo"       "$FILE is not a regular file." "$(error_of ssh_keys_path_check)"
reset ; mkdir $FILE             ; is "path: directory"  "$FILE is not a regular file." "$(error_of ssh_keys_path_check)"
reset "x\n" ; ln $FILE $DIR/other
is "path: hard link" "$FILE has more than one hard link. Refusing to manage SSH keys through it." "$(error_of ssh_keys_path_check)"

reset ; echo old > $OUT ; ssh_keys_read $OUT ; is "read: missing" "0" "$(stat -c %s $OUT)"
reset 'a\0b\r\nc' ; ssh_keys_read $OUT ; is "read: bytes" "$(sha256sum < $FILE)" "$(sha256sum < $OUT)"
chown root:root $FILE ; ssh_keys_read $OUT ; is "read: root owned" "$(sha256sum < $FILE)" "$(sha256sum < $OUT)"
reset ; ln -s /etc/shadow $FILE
is "read: swapped link" "Could not read $FILE. 0" "$(error_of ssh_keys_read $OUT) $(stat -c %s $OUT)"
reset ; mkfifo $FILE ; is "read: fifo does not hang" "0" "$(ssh_keys_read $OUT ; stat -c %s $OUT)"

printf '# c\n\n  # d\none\n \t\n two \nthree' > $OUT ; ssh_keys_list $OUT
is "list: numbers" "4 6 7" "$(IFS=' ' ; echo "${KEY_LINENO[*]}")"
is "list: lines" "one| two |three" "$(IFS='|' ; echo "${KEY_LINES[*]}")"

rm -rf $DIR                      ; is "count: no .ssh"   "none" "$(ssh_keys_summary alice)"
reset                            ; is "count: no file"   "none" "$(ssh_keys_summary alice)"
reset "# c\n\n"                  ; is "count: comments"  "none" "$(ssh_keys_summary alice)"
reset "$ED1 a\n"                 ; is "count: one"       "1 key" "$(ssh_keys_summary "$(id -u alice)")"
reset "$ED1 a\n$RSA1"            ; is "count: two"       "2 keys" "$(ssh_keys_summary alice)"
reset "$ED1 a\nx\n"              ; is "count: 1+1"       "1 key, 1 invalid" "$(ssh_keys_summary alice)"
reset "x\nssh-dss AAAA\n"        ; is "count: 0+2"       "0 keys, 2 invalid" "$(ssh_keys_summary alice)"
reset ; ln -s /none $FILE        ; is "count: link"      "unavailable" "$(ssh_keys_summary alice)"

##### home directory warning

FIX="sshd will ignore these keys until this is fixed."
home() { chown "$1" /home/alice ; chmod "$2" /home/alice ; ssh_keys_home_warning ; }
is "home: ok"        "" "$(home alice 0755)"
is "home: root"      "" "$(home root 0755)"
is "home: 0775"      "/home/alice is writable by group or others (0775). $FIX" "$(home alice 0775)"
is "home: 0757"      "/home/alice is writable by group or others (0757). $FIX" "$(home alice 0757)"
is "home: setgid"    "/home/alice is writable by group or others (2775). $FIX" "$(home alice 2775)"
is "home: bob"       "/home/alice is owned by bob. $FIX" "$(home bob 00755)"
is "home: both"      "/home/alice is owned by bob. /home/alice is writable by group or others (0777). $FIX" "$(home bob 00777)"
home alice 00755

##### saving

# try ARGUMENTS...: print the return code and message of a change
try() {
  local rc
  KEY_ERROR=""
  ssh_keys_change "$@"
  rc=$?
  echo "$rc $KEY_ERROR"
}
# has NAME CONTENT: the file has exactly this content and correct permissions
has() {
  is "$1: content" "$(printf "$2" | od -c)" "$(od -c < $FILE)"
  is "$1: modes" "700 alice:alice 600 alice:alice" "$(stat -c '%a %U:%G' $DIR $FILE | paste -sd' ')"
  is "$1: no leftovers" "authorized_keys" "$(ls -A $DIR)"
}

rm -rf $DIR           ; is "add: no .ssh" "0 " "$(try add "$ED1 a")" ; has "add: no .ssh" "$ED1 a\n"
reset                 ; is "add: no file" "0 " "$(try add "  $ED1 a ")" ; has "add: no file" "$ED1 a\n"
reset ""              ; try add "$ED1" > /dev/null ; has "add: empty file" "$ED1\n"
reset "# c\n\n$ED1 a" ; try add "$ED2 b" > /dev/null ; has "add: no final newline" "# c\n\n$ED1 a\n$ED2 b\n"
reset "$ED1 a "       ; try add "$ED2 b" > /dev/null ; has "add: final space" "$ED1 a \n$ED2 b\n"
reset '#a\0b\r\n'     ; try add "$ED2 b" > /dev/null ; has "add: odd bytes" "#a\0b\r\n$ED2 b\n"

THREE="$ED1 a\n# n\r\n$ED2 b\n$RSA1 c"
EC1=$(key ec256)
reset "$THREE" ; is "replace: first" "0 " "$(try replace "$EC1 x" 1 "$ED1 a")" ; has "replace: first" "$EC1 x\n# n\r\n$ED2 b\n$RSA1 c"
reset "$THREE" ; try replace "$EC1 x" 3 "$ED2 b" > /dev/null ; has "replace: middle" "$ED1 a\n# n\r\n$EC1 x\n$RSA1 c"
reset "$THREE" ; try replace "$EC1 x" 4 "$RSA1 c" > /dev/null ; has "replace: last" "$ED1 a\n# n\r\n$ED2 b\n$EC1 x\n"
reset "$THREE" ; is "delete: first" "0 " "$(try delete "" 1 "$ED1 a")" ; has "delete: first" "# n\r\n$ED2 b\n$RSA1 c"
reset "$THREE" ; try delete "" 3 "$ED2 b" > /dev/null ; has "delete: middle" "$ED1 a\n# n\r\n$RSA1 c"
reset "$THREE" ; try delete "" 4 "$RSA1 c" > /dev/null ; has "delete: last" "$ED1 a\n# n\r\n$ED2 b\n"
reset "$ED1 a\n" ; try delete "" 1 "$ED1 a" > /dev/null ; has "delete: only" ""

CHANGED="2 The file has changed, please try again."
reset "$THREE"
is "changed: replace" "$CHANGED" "$(try replace "$EC1 x" 1 "$ED2 b")"
is "changed: delete"  "$CHANGED" "$(try delete "" 1 "$ED1 other")"
is "changed: shorter" "$CHANGED" "$(try delete "" 9 "$ED1 a")"
is "invalid add"      "1 No key entered." "$(try add " ")"
is "invalid replace"  "1 Not a valid SSH public key." "$(try replace "x" 1 "$ED1 a")"
DUP="1 This key is already in the list"
is "dup: add"         "$DUP (a)." "$(try add "no-pty $ED1 new")"
is "dup: replace"     "$DUP (a)." "$(try replace "$ED1 x" 3 "$ED2 b")"
has "refused" "$THREE"
reset "$RSA1\n"       ; is "dup: no comment" "$DUP (no comment)." "$(try add "$RSA1 x")"
reset "$ED1 a\n$ED1 b\n" ; is "dup: existing pair" "0 " "$(try replace "$ED1 c" 2 "$ED1 b")"
has "dup: existing pair" "$ED1 a\n$ED1 c\n"

reset "$ED1 a\n" ; chown root:root $DIR $FILE ; chmod 2755 $DIR ; chmod 0644 $FILE
is "repair" "0 " "$(try add "$ED2 b")" ; has "repair" "$ED1 a\n$ED2 b\n"

groupadd staff2 ; usermod -g staff2 alice ; ssh_keys_user alice
try delete "" 1 "$ED1 a" > /dev/null
is "primary group" "staff2 staff2" "$(stat -c %G $DIR $FILE | paste -sd' ')"
usermod -g alice alice ; ssh_keys_user alice

# The write itself runs as the user: with the checks out of the way, as after a
# swap that wins the race, root-owned targets stay out of reach
mkdir -m 0755 /etc/rootdir ; echo secret > /etc/rootdir/authorized_keys
rm -rf $DIR ; ln -s /etc/rootdir $DIR ; echo evil > /tmp/evil
( ssh_keys_path_check() { : ; } ; ssh_keys_save /tmp/evil )
is "race: message" "Could not save the SSH keys for alice: $DIR was replaced" \
   "$(ssh_keys_path_check() { : ; } ; ssh_keys_save /tmp/evil ; echo "$KEY_ERROR" | paste -sd' ')"
is "race: target content" "secret" "$(cat /etc/rootdir/authorized_keys)"
is "race: target owner" "root:root 755 root:root 644" "$(stat -c '%U:%G %a' /etc/rootdir /etc/rootdir/authorized_keys | paste -sd' ')"

# A home that is itself reached through a symlink is fine
rm -rf $DIR ; ln -s /home/alice /home/link ; usermod -d /home/link alice ; ssh_keys_user alice
install -d -o root -g root $DIR
is "symlinked home" "0 " "$(try add "$ED1 a")" ; has "symlinked home" "$ED1 a\n"
usermod -d /home/alice alice ; ssh_keys_user alice

SK_BACKUP=$(getent passwd alice | cut -d: -f6)
install -d -o alice -g alice /small/alice ; usermod -d /small/alice alice ; ssh_keys_user alice
is "full: setup" "0 " "$(try add "$ED1 a")"
dd if=/dev/zero of=/small/fill bs=1k 2> /dev/null
is "full: error" "2 Could not save the SSH keys for alice:" "$(try add "$RSA1 b" | head -n 1)"
is "full: reason" "1" "$(try add "$RSA1 b" | grep -c 'No space left on device')"
is "full: content" "$ED1 a" "$(cat /small/alice/.ssh/authorized_keys)"
is "full: no leftovers" "authorized_keys" "$(ls -A /small/alice/.ssh)"
usermod -d "$SK_BACKUP" alice
is "no temp files" "" "$(ls /tmp | grep '^lunar')"

##### property menu

# password STATE: the PASSWORD value list_user_data shows, and its errors
password() {
  usermod -p "$1" bob
  list_user_data "$(id -u bob)" 2>&1 | grep -e '^PASSWORD' -e ' line ' | cut -f2 | tr -d ' '
}
is "password: !"    "!"                "$(password '!')"
is "password: x"    "x"                "$(password 'x')"
is "password: hash" "****************" "$(password '$6$abc$def')"
is "password: locked hash" "****************" "$(password '!$6$abc$def')"

echo "$((COUNT - FAILED)) of $COUNT passed"
[ $FAILED -eq 0 ]
