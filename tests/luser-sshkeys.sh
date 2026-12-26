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

#### NEXT ####

echo "$((COUNT - FAILED)) of $COUNT passed"
[ $FAILED -eq 0 ]
