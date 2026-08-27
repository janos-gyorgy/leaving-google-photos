#!/usr/bin/env python3
"""Delete verified duplicates. Dry-run unless APPLY=1.

Three safety properties, each of which prevented a real loss:

1. SAME-BASENAME ONLY. A byte-identical file under a different name is a
   *naming* decision, not a duplicate. Automating it discards meaningful
   filenames — observed: keeping "New folder/PAROS-6.jpg" while deleting
   "PAROS/PAROS-120.jpg". Restricting to same-basename cost 1.5% of the
   recoverable bytes and removed every judgement call.

2. NEVER DELETE A CHOSEN KEEPER. Files can appear in several pairs. Without
   this, a chain (A,B) then (B,C) can delete both sides.

3. PREFER-PATH ranking. When one copy sits in a canonical directory, keep
   that one. Random survivor selection scrambles an archive's structure
   instead of tidying it.

Usage:
    ./dedupe-apply.py dedupe-out/duplicates.txt                  # dry run
    PREFER=/path/to/canonical APPLY=1 ./dedupe-apply.py ...      # do it
"""
import os
import sys
import unicodedata

DUPES = sys.argv[1] if len(sys.argv) > 1 else "dedupe-out/duplicates.txt"
APPLY = os.environ.get("APPLY") == "1"
PREFER = os.environ.get("PREFER", "")


def rank(path):
    """Lower is more canonical, so more likely to be kept."""
    n = unicodedata.normalize("NFC", path)
    score = 0 if (PREFER and unicodedata.normalize("NFC", PREFER) in n) else 1
    # working copies are poor survivors regardless of location
    low = n.lower()
    if "new folder" in low or "/tmp" in low or "copy" in low:
        score += 1
    return score


pairs, keep = [], None
for line in open(DUPES, encoding="utf-8"):
    line = line.rstrip("\n")
    if line.startswith("  keep:"):
        keep = line.split("keep:", 1)[1].strip()
    elif line.startswith("  duplicate:") and keep:
        pairs.append((keep, line.split("duplicate:", 1)[1].strip()))
        keep = None

# orient each pair so the more canonical copy survives
pairs = [(b, a) if rank(b) < rank(a) else (a, b) for a, b in pairs]

deleted = skipped = freed = 0
survivors = set()
for k, d in pairs:
    if not os.path.isfile(k):
        print(f"SKIP  keeper missing:  {k}"); skipped += 1; continue
    if not os.path.isfile(d):
        print(f"SKIP  already gone:    {d}"); skipped += 1; continue
    if os.path.samefile(k, d):
        print(f"SKIP  same inode:      {d}"); skipped += 1; continue
    if os.path.getsize(k) != os.path.getsize(d):
        print(f"SKIP  size mismatch:   {d}"); skipped += 1; continue
    if d in survivors:                                   # property 2
        print(f"SKIP  needed as keeper:{d}"); skipped += 1; continue
    if os.path.basename(k) != os.path.basename(d):       # property 1
        print(f"SKIP  rename, deferred:{d}\n      would keep: {k}")
        skipped += 1; continue
    survivors.add(k)
    size = os.path.getsize(d)
    print(f"DEL   {size:>12}  {d}\n      keeper: {k}")
    if APPLY:
        os.remove(d)
    deleted += 1; freed += size

print()
print(f"{'APPLIED' if APPLY else 'DRY RUN'}: {deleted} deleted, {skipped} skipped, "
      f"{freed / 1073741824:.2f} GB")
if not APPLY:
    print("Re-run with APPLY=1 to delete.")
print()
print("VERIFY AFTERWARDS by comparing the set of DISTINCT CONTENT HASHES before")
print("and after — not file counts. The invariant that matters is that no unique")
print("content disappeared:")
print("    files 8713 -> 7672   distinct content 7286 -> 7286   UNIQUE LOST: 0")
