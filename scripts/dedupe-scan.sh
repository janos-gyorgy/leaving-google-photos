#!/usr/bin/env bash
# Find byte-identical duplicates under one or more roots.
#
#   ./dedupe-scan.sh /path/one /path/two
#
# Groups by exact byte size first, then hashes only within collisions — on a
# real archive this reduced 240GB of hashing to 65GB. Writes duplicates.txt
# for dedupe-apply.py to consume.
set -uo pipefail
OUT="${OUT:-./dedupe-out}"; mkdir -p "$OUT"
LIST="$OUT/all-files.tsv"; DUPES="$OUT/duplicates.txt"
MINSIZE="${MINSIZE:-1048576}"      # ignore anything under 1MB

[ $# -ge 1 ] || { echo "usage: $0 <root> [root...]"; exit 1; }

echo "=== indexing ==="
find "$@" -type f \
  -not -path '*RECYCLE.BIN*' -not -path '*System Volume Information*' \
  -not -path '*/.Trash*' -printf '%s\t%p\n' 2>/dev/null | sort -n > "$LIST"
printf '  %d files, %.1fG\n' "$(wc -l < "$LIST")" \
  "$(awk -F'\t' '{s+=$1} END{print s/1073741824}' "$LIST")"

echo "=== size collisions (only these need hashing) ==="
awk -F'\t' -v m="$MINSIZE" '{c[$1]++} END{for(s in c) if(c[s]>1 && s>m) print s}' "$LIST" \
  | sort -n > "$OUT/candidate-sizes.txt"
printf '  %d distinct sizes with >1 file\n' "$(wc -l < "$OUT/candidate-sizes.txt")"

echo "=== hashing candidates ==="
: > "$DUPES"; RECOVER=0
while read -r size; do
  mapfile -t paths < <(awk -F'\t' -v s="$size" '$1==s {print $2}' "$LIST")
  declare -A seen=()
  for p in "${paths[@]}"; do
    h=$(sha256sum "$p" 2>/dev/null | cut -d' ' -f1); [ -z "$h" ] && continue
    if [ -n "${seen[$h]:-}" ]; then
      { echo "DUP  $size"; echo "  keep:      ${seen[$h]}"; echo "  duplicate: $p"; echo; } >> "$DUPES"
      RECOVER=$((RECOVER+size))
    else seen[$h]="$p"; fi
  done
  unset seen
done < "$OUT/candidate-sizes.txt"

echo
echo "=== result ==="
echo "  duplicate pairs: $(grep -c '^DUP' "$DUPES")"
awk -v b="$RECOVER" 'BEGIN{printf "  recoverable:     %.2f GB\n", b/1073741824}'
echo "  detail:          $DUPES"
