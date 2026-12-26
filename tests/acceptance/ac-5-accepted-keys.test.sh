#!/bin/bash
. "$(dirname "$0")/helpers.sh"

# AC-5: accepted keys are saved exactly as typed
EC256=$(genkey ec256 ecdsa 256)
EC384=$(genkey ec384 ecdsa 384)
EC521=$(genkey ec521 ecdsa 521)

# sk- keys need hardware to generate: build structurally valid public blobs
python3 - /tmp/keys/ec256.pub > /tmp/keys/sk <<'PY'
import base64, os, struct, sys
s = lambda b: struct.pack('>I', len(b)) + b
def line(t, *parts):
    print(t, base64.b64encode(b''.join(s(p) for p in (t.encode(),) + parts)).decode())
line('sk-ssh-ed25519@openssh.com', os.urandom(32), b'ssh:')
# a real point on nistp256, taken from a generated ecdsa key
blob = base64.b64decode(open(sys.argv[1]).read().split()[1])
fields = []
while blob:
    n = struct.unpack('>I', blob[:4])[0]
    fields.append(blob[4:4 + n])
    blob = blob[4 + n:]
line('sk-ecdsa-sha2-nistp256@openssh.com', b'nistp256', fields[2], b'ssh:')
PY
SKED=$(sed -n 1p /tmp/keys/sk)
SKEC=$(sed -n 2p /tmp/keys/sk)
for k in "$SKED" "$SKEC"; do
  printf '%s\n' "$k" > /tmp/keys/check.pub
  ssh-keygen -l -f /tmp/keys/check.pub >/dev/null || fail "test fixture: invalid sk key $k"
done

for line in \
  "$ED1 c" "$RSA1 c" "$EC256 c" "$EC384 c" "$EC521 c" \
  "$SKED c" "$SKEC c" \
  "$ED1" \
  "$ED1 alice at home" \
  "from=\"10.0.0.*\" $ED1" \
  "command=\"echo \\\"a b\\\"\",no-pty $ED1 job" \
  "bogusopt $ED1"
do
  CASE=$line
  reset_ssh
  new_run
  open_keys
  add_box "$line"
  close_keys
  run_luser
  assert_lines "$AK" "$line"
done

pass
