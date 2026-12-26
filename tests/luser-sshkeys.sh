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

#### NEXT ####

echo "$((COUNT - FAILED)) of $COUNT passed"
[ $FAILED -eq 0 ]
