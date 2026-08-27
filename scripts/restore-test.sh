#!/usr/bin/env bash
# Restore a deliberate spread of files from a restic repo and checksum them
# against the live originals.
#
#   RESTIC_REPOSITORY=... RESTIC_PASSWORD=... ./restore-test.sh /scratch/dir
#
# `restic check` verifies repository structure. It is not a restore test.
# This picks files that stress the path: a large one, a RAW, a non-ASCII
# filename, and the application's database dump.
set -uo pipefail
SCRATCH="${1:?usage: $0 <scratch-dir>}"
: "${RESTIC_REPOSITORY:?set RESTIC_REPOSITORY}"
: "${RESTIC_PASSWORD:?set RESTIC_PASSWORD}"
R="${RESTIC:-restic}"

SNAP=$("$R" snapshots --json 2>/dev/null | python3 -c 'import json,sys;print(json.load(sys.stdin)[-1]["short_id"])')
echo "=== snapshot under test: $SNAP ==="
rm -rf "$SCRATCH"; mkdir -p "$SCRATCH"

"$R" ls "$SNAP" --json 2>/dev/null | python3 -c '
import json, sys, random
files=[]
for line in sys.stdin:
    try: o=json.loads(line)
    except Exception: continue
    if o.get("type")=="file" and o.get("size"):
        files.append((o["size"], o["path"]))
if not files: sys.exit("no files in snapshot")
picks=[]
def grab(pred, n=1):
    c=sorted([f for f in files if pred(f[1])], reverse=True)
    picks.extend(p for _,p in c[:n])
grab(lambda p: True, 1)                                   # the largest file
grab(lambda p: p.lower().endswith((".nef",".cr2",".arw",".dng")), 1)
grab(lambda p: any(ord(ch)>127 for ch in p), 1)           # non-ASCII path
grab(lambda p: p.endswith((".sql",".sql.gz",".dump")), 1) # database dump
random.seed(42); picks += [p for _,p in random.sample(files, min(4,len(files)))]
print("\n".join(dict.fromkeys(picks)))
' > /tmp/restore-picks.txt

echo "=== restoring $(wc -l < /tmp/restore-picks.txt) files ==="
while read -r f; do
  "$R" restore "$SNAP" --target "$SCRATCH" --include "$f" 2>&1 | grep -vE '^restoring|^$'
done < /tmp/restore-picks.txt

echo; echo "=== comparing against live originals ==="
PASS=0; FAIL=0; START=$(date +%s); BYTES=0
while read -r f; do
  rest="$SCRATCH$f"
  [ -f "$rest" ] || { echo "  MISSING   $f"; FAIL=$((FAIL+1)); continue; }
  [ -f "$f" ]    || { echo "  NO SOURCE $f (deleted since backup?)"; continue; }
  a=$(sha256sum "$f"    | cut -d' ' -f1)
  b=$(sha256sum "$rest" | cut -d' ' -f1)
  sz=$(stat -c%s "$rest"); BYTES=$((BYTES+sz))
  if [ "$a" = "$b" ]; then
    printf '  OK   %9s  %s\n' "$(numfmt --to=iec "$sz")" "${f#/}"; PASS=$((PASS+1))
  else
    printf '  FAIL %9s  %s\n' "$(numfmt --to=iec "$sz")" "${f#/}"; FAIL=$((FAIL+1))
  fi
done < /tmp/restore-picks.txt
EL=$(( $(date +%s) - START ))

echo
echo "=== RESULT: $PASS passed, $FAIL failed ==="
# Record throughput: it turns "I'll restore over lunch" into a real estimate.
[ "$EL" -gt 0 ] && [ "$BYTES" -gt 0 ] && \
  awk -v b="$BYTES" -v s="$EL" 'BEGIN{printf "  throughput: %.1f MB/s — a 200GB restore would take %.1f hours\n", b/s/1048576, (200*1073741824)/(b/s)/3600}'
[ "$FAIL" = "0" ] && echo "  RESTORE TEST PASSED" || { echo "  RESTORE TEST FAILED"; exit 1; }
