#!/usr/bin/env bash
# HEVC-transcode a media tree. Sources are NEVER modified or deleted.
#
#   ./transcode-batch.sh /source /dest           # dry run
#   ./transcode-batch.sh /source /dest run       # do it
#
# Resumable: re-running skips anything already produced.
#
# ONLY RUN THIS AFTER THE SOURCES ARE IN A VERIFIED BACKUP. Re-encoding is
# lossy and irreversible; a verified backup turns a bad batch from data loss
# into a restore.
set -uo pipefail

SRC="${1:?usage: $0 <source-dir> <dest-dir> [run]}"
OUT="${2:?usage: $0 <source-dir> <dest-dir> [run]}"
MODE="${3:-dry}"
QP="${QP:-24}"
VAAPI_DEV="${VAAPI_DEV:-/dev/dri/renderD128}"
SKIPLIST="${SKIPLIST:-}"          # optional: file of paths to skip (duplicates)
LOG="${LOG:-$OUT/.transcode.log}"

die(){ echo "FAIL: $*" >&2; exit 1; }

mkdir -p "$OUT" 2>/dev/null
# Check writability up front. A silent mkdir failure otherwise produces one
# identical error per file — observed: 783 of them before anyone noticed.
touch "$OUT/.wtest" 2>/dev/null || die "$OUT is not writable"
rm -f "$OUT/.wtest"
command -v ffmpeg  >/dev/null || die "ffmpeg not found"
command -v ffprobe >/dev/null || die "ffprobe not found"

mapfile -t VIDS < <(find "$SRC" -type f \
  \( -iname '*.mp4' -o -iname '*.mov' -o -iname '*.avi' -o -iname '*.mts' \
     -o -iname '*.m2ts' -o -iname '*.mkv' \) \
  -not -path '*RECYCLE.BIN*' -not -path '*System Volume Information*' \
  -not -path '*/.Trash*' 2>/dev/null | sort)

echo "found ${#VIDS[@]} video files"
n=0; ok=0; skip=0; fail=0; ib=0; ob=0

for src in "${VIDS[@]}"; do
  n=$((n+1))
  [ -n "$SKIPLIST" ] && grep -qxF "$src" "$SKIPLIST" 2>/dev/null && { skip=$((skip+1)); continue; }

  rel="${src#"$SRC"/}"
  dst="$OUT/${rel%.*}.hevc.mp4"
  [ -f "$dst" ] && { skip=$((skip+1)); continue; }

  info=$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name \
         -show_entries format=duration -of default=nw=1:nk=1 "$src" 2>/dev/null)
  vcodec=$(echo "$info" | sed -n 1p)
  dur=$(echo "$info" | sed -n 2p | cut -d. -f1)

  # re-encoding an already-modern codec is generational loss for no gain
  case "$vcodec" in
    hevc|h265|av1|vp9) echo "SKIP already-$vcodec  $src" >>"$LOG"; skip=$((skip+1)); continue ;;
    "")                echo "SKIP unreadable     $src" >>"$LOG"; skip=$((skip+1)); continue ;;
  esac
  { [ -z "$dur" ] || [ "$dur" -lt 2 ]; } 2>/dev/null && { skip=$((skip+1)); continue; }

  osz=$(stat -c%s "$src")
  if [ "$MODE" != "run" ]; then
    printf '[%4d/%4d] would encode %9s  %s\n' "$n" "${#VIDS[@]}" "$(numfmt --to=iec "$osz")" "$rel"
    continue
  fi

  mkdir -p "$(dirname "$dst")" || { echo "SKIP mkdir failed: $dst" >>"$LOG"; fail=$((fail+1)); continue; }

  # Uncompressed PCM audio can exceed the size of the HEVC video stream.
  acodec=$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_name \
           -of default=nw=1:nk=1 "$src" 2>/dev/null | head -1)
  case "$acodec" in pcm_*|adpcm_*|"") AOPT=(-c:a aac -b:a 192k) ;; *) AOPT=(-c:a copy) ;; esac

  printf '[%4d/%4d] %9s  %s ... ' "$n" "${#VIDS[@]}" "$(numfmt --to=iec "$osz")" "$(basename "$src")"
  tmp="$dst.part"
  # -f mp4 is REQUIRED: ffmpeg cannot infer a container from ".part" and
  # refuses to guess, failing every file instantly.
  if ffmpeg -v error -nostdin \
       -init_hw_device "vaapi=hw:$VAAPI_DEV" -filter_hw_device hw \
       -i "$src" -vf 'format=nv12,hwupload' -c:v hevc_vaapi -qp "$QP" \
       "${AOPT[@]}" -tag:v hvc1 -movflags +faststart -f mp4 "$tmp" -y 2>>"$LOG"; then
    ndur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$tmp" 2>/dev/null | cut -d. -f1)
    # verify duration before accepting: a truncated encode looks fine for the
    # first ten seconds, which is how people lose things
    if [ -n "$ndur" ] && [ "$(( ndur > dur ? ndur - dur : dur - ndur ))" -le 2 ]; then
      mv "$tmp" "$dst"
      touch -r "$src" "$dst"       # timestamps carry the chronology
      nsz=$(stat -c%s "$dst"); ok=$((ok+1)); ib=$((ib+osz)); ob=$((ob+nsz))
      echo "-> $(numfmt --to=iec "$nsz") ($(awk -v a="$osz" -v b="$nsz" 'BEGIN{printf "%.0f%%", (1-b/a)*100}'))"
    else
      rm -f "$tmp"; fail=$((fail+1)); echo "FAILED duration check ($dur vs ${ndur:-?})"
    fi
  else
    rm -f "$tmp"; fail=$((fail+1)); echo "FAILED encode (see $LOG)"
  fi
done

echo
echo "encoded=$ok skipped=$skip failed=$fail"
[ "$ib" -gt 0 ] && awk -v a="$ib" -v b="$ob" \
  'BEGIN{printf "  %.1fG -> %.1fG  (%.0f%% saved)\n", a/1073741824, b/1073741824, (1-b/a)*100}'
echo "  sources untouched in $SRC"
