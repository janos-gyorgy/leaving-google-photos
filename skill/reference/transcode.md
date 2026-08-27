# Transcode

## Only after the originals are backed up

Re-encoding is lossy and irreversible. Doing it after a verified backup turns
a bad batch job from a permanent loss into a restore.

Afterwards, prune the pre-transcode snapshots — but only once you have
actually looked at the output.

## Why the wins are so large

- Video editors export finished films at absurd bitrates. 32 Mbit/s for 1080p
  is roughly 4x what it needs.
- Action cameras write a fixed high bitrate regardless of content — a static
  720p clip at 47 Mbit/s is ~10x oversized.

Measured: **133.7 GB → 38.2 GB, 71% saved, 774 files, zero failures, 3h22m**
with hardware encoding.

## Hardware vs software

| | speed | size | use for |
|---|---|---|---|
| software x265 | 1x | baseline | a handful of finished films |
| hardware (VAAPI/QSV/NVENC) | 5-7x | ~0-10% larger | everything else |

Measured on one machine: 140s → 29.5s for the same clip, with **identical
output size**. Software-only would have turned an afternoon into a week.

Test hardware encoding before planning around it — driver and group
membership both have to be right, and the failure is not obvious.

## Non-obvious failures

- **A `.part` temp extension breaks ffmpeg.** It cannot infer a container
  format from an unknown extension and refuses to guess. Pass `-f mp4`
  explicitly, or use a real extension.
- **Uncompressed PCM audio can outweigh the entire HEVC video stream.** Camera
  clips often carry it. Re-encode audio to AAC rather than `-c:a copy`; one
  test file went 28 MB → 22 MB from that alone.
- **Verify the output directory is writable before the batch**, not on file
  one. A silent `mkdir` failure produced 783 identical errors.
- **Exclude junk before spending encoder hours on it** — recycle bins, system
  folders, downloaded films sitting in a media directory.

## Safety rules

- Never transcode in place. Write alongside, verify, then delete.
- **Compare duration with `ffprobe`** before accepting any output. A truncated
  encode that looks fine for ten seconds is how people lose things.
- **`touch -r` the original onto the output.** Timestamps *are* the chronology
  of family video; losing them destroys what made it worth keeping.
- **Skip anything already in a modern codec.** Re-encoding HEVC or AV1 is
  generational loss for no gain.
- Make the job resumable. It will be interrupted.
