#!/usr/bin/env python3
"""Census video files and predict HEVC output size. Read-only.

Run this before a transcode batch. It answers "how much would I actually get
back", which decides whether the batch is worth the hours.

    ./video-survey.py /path/to/media [...]
"""
import collections
import concurrent.futures as cf
import json
import os
import subprocess
import sys

EXT = {".mp4", ".mov", ".avi", ".mts", ".m2ts", ".mkv", ".wmv", ".3gp", ".mpg", ".mpeg"}
MODERN = {"hevc", "h265", "av1", "vp9"}
SKIP_DIRS = ("RECYCLE.BIN", "System Volume Information", "/.Trash")


def probe(path):
    try:
        r = subprocess.run(
            ["ffprobe", "-v", "error", "-print_format", "json",
             "-show_format", "-show_streams", path],
            capture_output=True, text=True, timeout=120)
        d = json.loads(r.stdout)
        v = next((s for s in d.get("streams", []) if s.get("codec_type") == "video"), None)
        if not v:
            return None
        fmt = d.get("format", {})
        dur = float(fmt.get("duration") or v.get("duration") or 0)
        size = int(fmt.get("size") or os.path.getsize(path))
        num, den = (v.get("r_frame_rate", "0/1").split("/") + ["1"])[:2]
        fps = float(num) / float(den) if float(den or 0) else 0
        return dict(path=path, size=size, dur=dur, codec=v.get("codec_name", "?"),
                    w=int(v.get("width") or 0), h=int(v.get("height") or 0), fps=fps,
                    mbit=(size * 8 / dur / 1e6) if dur > 0 else 0)
    except Exception:
        return None


def target_mbit(r):
    """Visually transparent HEVC bitrate for this resolution and framerate."""
    px = r["w"] * r["h"]
    base = 18.0 if px >= 3840 * 2000 else \
           10.0 if px >= 2560 * 1400 else \
            8.0 if px >= 1920 * 1000 else \
            4.0 if px >= 1280 * 700 else 2.0
    return base * 1.5 if r["fps"] > 45 else base


roots = sys.argv[1:] or ["."]
files = [os.path.join(dp, fn)
         for root in roots
         for dp, _, fns in os.walk(root)
         for fn in fns
         if os.path.splitext(fn)[1].lower() in EXT
         and not any(s in dp for s in SKIP_DIRS)]

print(f"probing {len(files)} video files...", flush=True)
with cf.ThreadPoolExecutor(max_workers=8) as ex:
    res = [r for r in ex.map(probe, files) if r]

G = 1073741824
cur = new = 0
skipped = []
for r in res:
    tgt = target_mbit(r)
    if r["codec"] in MODERN or r["mbit"] <= tgt * 1.15 or r["dur"] <= 0:
        r["new"] = r["size"]; skipped.append(r)     # already efficient
    else:
        r["new"] = int(tgt * 1e6 * r["dur"] / 8)
    cur += r["size"]; new += r["new"]

print()
print(f"  {'now':>9} {'after':>9} {'saved':>9}")
print(f"  {cur/G:8.1f}G {new/G:8.1f}G {(cur-new)/G:8.1f}G   "
      f"({(1-new/cur)*100:.0f}% of {len(res)} files)" if cur else "  no video found")
print()
print(f"  already efficient, will be skipped: {len(skipped)} files, "
      f"{sum(r['size'] for r in skipped)/G:.1f}G")
print()
print("=== biggest wins ===")
for r in sorted((r for r in res if r not in skipped),
                key=lambda r: r["size"] - r["new"], reverse=True)[:12]:
    print(f"  {r['size']/G:6.2f}G -> {r['new']/G:5.2f}G  saves {(r['size']-r['new'])/G:5.2f}G  "
          f"{r['codec']:>5} {r['w']}x{r['h']} {r['mbit']:5.1f}Mb/s {r['dur']/60:5.1f}min")
    print(f"        {r['path']}")
print()
print("=== codecs ===")
for c, n in collections.Counter(r["codec"] for r in res).most_common():
    print(f"  {c:<12} {n:>5}")
print()
print("NOTE: these are model estimates. Encode 2-3 real files and compare before")
print("committing to a batch — content varies enormously. Static footage can hit")
print("90%+; motion-heavy 60fps material behaves very differently.")
