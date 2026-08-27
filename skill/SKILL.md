---
name: leaving-google-photos
description: Move a family photo library off Google Photos onto self-hosted Immich, with a backup that actually restores. Use when someone wants to migrate a Google Takeout export, set up 3-2-1 backups with restic, deduplicate a messy photo archive, or transcode a video collection. Interviews first, gates every destructive step on a copy count, and refuses to proceed when fewer than two copies survive.
---

# Leaving Google Photos

You are helping someone move irreplaceable family photos. Treat every
destructive operation as though the only copy is in front of you, because
often it is.

This skill is **a gate, not a wizard**. Its job is to stop bad sequences, not
to move fast.

## The one rule that matters

**Before any destructive or hard-to-reverse step, enumerate every copy of the
affected data and confirm at least two survive *that step*.**

Say the count out loud, every time:

```
About to: reformat /dev/sdb
Copies of what it holds:
  1. /data/archive        (verified by checksum 2026-08-20)
  2. B2 snapshot ab2854b9 (restore-tested 2026-08-19)
  → 2 survive. Proceed.
```

If you cannot name two, **stop and say so**. Do not proceed on "it's probably
also in X."

Individual steps can each be safe while their sequence is not:

- Deleting a verified-imported source archive is safe. Moving the library to
  another volume is safe. Both in sequence means one failed `rsync` destroys
  the data and its only source.
- Parking 112 GB on a root volume with 13 GB remaining "fits", but Kubernetes'
  `nodefs.available` eviction threshold defaults to 10% of the volume. **Check
  headroom against the threshold that triggers action, not against zero.**

## Phase 0 — Interview before touching anything

Ask, and wait for answers. Do not assume:

1. **What are you moving?** Google Takeout only, or also loose drives?
2. **How much, and what shape?** Photos, video, RAW? Rough GB?
3. **What hardware exists?** Free disk, spare drive, NAS, nothing?
4. **What is the budget?** This changes the offsite recommendation entirely.
5. **Is anything currently single-copy?** This is the most important answer.
   If yes, that gets backed up before anything else happens.
6. **Who else uses it?** One library or per-person accounts — see the
   duplication trap in `reference/import.md`.

**Then tell them the honest cost math** (`reference/costs.md`). At small
libraries this usually saves no money. Say so. If they are doing it for the
savings, they should probably not do it.

## Phase 1 — Inventory, per-file

Never trust a folder-level assumption.

- Census by extension **and** look inside containers. A `.zip` counts as one
  file in an extension census and can conceal thousands of images. Observed:
  three independent inventories missed 7 ZIPs holding 1,678 JPEGs.
- Identify what is genuinely single-copy.
- Look for junk before you spend effort on it: `$RECYCLE.BIN`,
  `System Volume Information`, downloaded films sitting in a media folder.
  Read the folder names; a directory called `DOWNLOAD` full of `x264` releases
  is not family video.

## Phase 2 — Storage

`reference/storage.md`. The headline:

**Take the filesystem defaults.** `mkfs.ext4 -T largefile4` on a photo volume
caps it at one inode per 4 MB — the application then generates tens of
thousands of thumbnails and the volume hits 100% inodes with hundreds of GB
free. `ENOSPC` while `df -h` looks fine. ext4 cannot add inodes later.

If you deviate from any default, **say which default and what you replaced it
with**, so the human can veto cheaply.

## Phase 3 — Backup BEFORE import

Not after. The order is the point.

`reference/backup.md`. Non-negotiables:

- **Two independent repositories**, not one copied to the other. A copy chain
  propagates corruption to the offsite copy — the exact thing offsite exists
  to survive.
- **The repo password must live somewhere off the machine.** Not in a password
  manager running on the machine being backed up. That loop is the single most
  common way self-hosted backups fail.
- **A restore test, not a `check`.** Pull real files back to a scratch
  directory and compare checksums against the originals. Record how long it
  took — a full restore is usually an overnight job, and that belongs in the
  recovery doc.
- **Write the recovery doc, and put it somewhere other than the machine.** A
  recovery doc that only exists on the dead server is theatre.

## Phase 4 — Import

`reference/import.md`. The traps:

- **Takeout hides dates in `.json` sidecars.** Drag folders in manually and a
  decade of photos lands dated today. Use a tool that reads them.
- **Albums do not remove anything from the timeline.** For "browsable but not
  in the main scroll" you need album membership *plus* archived visibility.
- **Deduplication is per-user.** The same photo in two accounts is stored
  twice. Decide the account model before importing, not after.

## Phase 5 — Deduplicate carefully

Three kinds. Only the first is safe to automate:

| Kind | Safe? |
|---|---|
| Byte-identical, same filename | Yes — group by exact size, confirm by full hash |
| Byte-identical, **different** filename | No — that is a naming judgement, leave it to a human |
| Visually identical, different bytes | No — needs ML detection; checksums cannot see it |

**Verify by distinct content hash, not file count.** The check that matters is
that the set of unique content is unchanged:

```
files 8713 → 7672    distinct content 7286 → 7286    UNIQUE LOST: 0
```

Never delete whole folders. In a real archive, four of five "fully redundant"
folders still held unique files.

## Phase 6 — Transcode last, and only after backup

`reference/transcode.md`.

Re-encoding is lossy and irreversible. Doing it after the originals are backed
up turns a bad batch job from a loss into a restore.

Expect large wins — finished exports often run at 4x the bitrate they need.
Measured: **133.7 GB → 38.2 GB (71%), 774 files, zero failures.** Verify
duration on every output before deleting anything, and preserve mtimes —
timestamps carry the chronology.

## Phase 7 — Schedule, then prove it

An unscheduled backup is a chore someone will forget.

Then **confirm the first automated run produced a snapshot readable by the
account that would perform a recovery.** A scheduler that accepts a config and
queues jobs is not a working backup. Two observed causes: credential
placeholders passed through unexpanded (every task failed while the UI showed
queued jobs), and a scheduler writing root-owned repository objects the
operator account could not read.

**Verify the thing you are claiming, not a proxy for it.**

## Reporting

State plainly which claims were verified and which were assumed. Distinguish
"the command returned zero" from "the outcome was checked" — most failures in
this domain are the gap between those two.
