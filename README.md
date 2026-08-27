# Leaving Google Photos

Consolidating a scattered family photo library onto self-hosted Immich, with a
backup that restores.

## The situation

The library was in four places at once, and no single one of them was complete:

- **The phone.** Recent years, backed up to Google Photos as they were taken.
- **Google Photos, on a 100 GB Google One plan.** Everything the phone had
  uploaded, going back further than the phone itself did.
- **External drives.** A wedding shoot delivered as JPEG plus ~2,000 Nikon
  NEF negatives, holiday footage from an action camera, and a decade of family
  photos in folders named by whoever last organised them.
- **Nowhere.** Editing projects, scanned material, and things that had only
  ever existed on one disk.

Two gaps only became visible once everything was in one place.

**A phone switch left a hole.** One year had a single asset in the phone's
local library. The photos from that year existed — they had been uploaded to
Google Photos at the time and never came back down to the new device. They
were in the Takeout export. **Your phone is not your archive**, even when it
feels like the place your photos live.

**The oldest photos were on neither.** Material predating the phone was not in
its local library, and much of it was not in the Photos app either — but it
was in the export. A Takeout is a superset of what the app shows you, and the
only way to find out what you actually have is to pull it and look.

## Why Immich

The requirement was not "a file server". It was **the thing my family already
knows how to use**: open an app, scroll a timeline, search for a person, share
an album. Anything that made photos harder to look at would have been
abandoned within a month.

Immich matches that closely enough that the switch is unremarkable to everyone
except the person administering it. Mobile app with background backup, a
timeline, albums, face grouping, search.

**Why not:**

- It is a service you now operate. Updates, disk space, a database.
- The mobile app is the migration's weakest link — if background upload stops
  working, backups silently stop.
- Face recognition and search need a machine-learning component that wants
  RAM. On a small box, that competes with everything else.
- **You are now the only person responsible for not losing the photos.** That
  is the entire trade.

If that last line reads as a warning rather than a feature, staying on Google
Photos is the correct decision.

## The backup plan

Three copies, two media, one offsite — and one of them tested.

```
                  phone ──┐
                          ├──► Immich ──► primary volume (NVMe)
   Google Takeout ────────┘                   │
                                              ├──► external HDD   (local restic repo)
                                              └──► object storage (offsite restic repo)
```

### Why an HDD as the first backup

Because restores are the point, and local restores are fast and free.

Pulling ~250 GB back from object storage is a 5-6 hour operation on a domestic
connection, measured. From a USB disk it is minutes, needs no internet, and
costs nothing. The overwhelmingly likely failure — a bad delete, a corrupted
import, a disk swap gone wrong — is one you want to fix over coffee, not
overnight.

A spinning drive is fine here. Backups are sequential writes; the disk is not
the bottleneck.

### Why object storage as well

The local disk sits in the same room as the server. Fire, theft, a lightning
strike on the same power rail, or ransomware that reaches a mounted volume
takes both copies at once. The offsite copy exists for the small set of events
that are total.

**Backblaze B2** at ~$6.95/TB/month, so ~$1.75/month for 250 GB. The decisive
feature is not the rate — it is **free egress up to 3x stored data**. A full
restore costs nothing, which means you can afford to test it. The same restore
from S3 at $0.09/GB would cost around $23, and a backup you are reluctant to
test is a backup you do not know works.

Cheaper providers exist (Storj, IDrive e2 at ~$4/TB — about EUR 8/year less).
For irreplaceable data, optimise for "restores correctly in five years", not
for 30% off.

**Not cold storage.** Glacier Deep Archive and equivalents are 5-6x cheaper
and architecturally incompatible with restic, which reads pack index metadata
on every operation. Using them means dropping restic for plain `rclone` and
losing deduplication, snapshots and cheap verification — to save ~EUR 20/year
on backups you then cannot test.

### Why restic

A plain copy — `rsync`, or dragging folders to a disk — mirrors your mistakes.
Delete a photo, run the sync, and the backup copy is gone too. You find out
weeks later.

restic gives you the three things a mirror does not:

- **Snapshots.** Point-in-time versions, so "restore how it looked last
  Tuesday" is a command rather than a wish. This covers your own errors, which
  are far more likely than a disk failure.
- **Client-side encryption.** The offsite provider stores ciphertext. Their
  security posture stops being your problem.
- **Deduplication.** Content-addressed chunks, so the second backup of 250 GB
  uploads only what changed. Measured here: 273 GiB scanned, 70 GiB actually
  uploaded.

**Two independent repositories, not one copied to the other.** `restic copy`
chains propagate repository corruption to the offsite copy — the exact failure
the offsite copy exists to survive. Two repos sharing only a password cost
double the chunking work and buy independent failure domains.

**The password must live somewhere other than the machine being backed up.**
A password manager running on that machine cannot hold the key to recovering
it. That loop is the most common way self-hosted backups fail.

### Retention, and what it costs

restic keeps every snapshot until told otherwise. Retention policy is the dial
between "how far back can I go" and "what do I pay".

The policy used here:

| | local (nightly) | offsite (weekly) |
|---|---|---|
| daily | 14 | — |
| weekly | 8 | 8 |
| monthly | 12 | 12 |
| yearly | — | 3 |

**Because restic deduplicates, snapshot count is almost free — what costs is
churn.** Twelve monthly snapshots of a photo library that only grows cost
barely more than one, because the unchanged 240 GB is stored once. A snapshot
is a list of references, not a copy.

So the real bill is driven by two things:

- **Total unique data.** ~250 GB → ~$1.75/month.
- **What you delete and then keep.** After transcoding 133 GB of video down to
  38 GB, the originals stay in older snapshots until those expire. Holding
  both for a retention window costs roughly EUR 1, once.

Practical consequence: **be generous with retention and disciplined about
churn.** Keeping a year of monthlies costs almost nothing. Repeatedly
re-encoding or reorganising the library is what moves the number.

One thing retention does *not* cover: it is not versioning for the provider's
sake. If the bucket has its own object-versioning enabled, restic's `prune`
deletes objects the provider then keeps anyway — and the bill grows on data
you already discarded. Set provider-side lifecycle to expire old versions
after ~30 days: enough to recover from a bad prune, not enough to accumulate.

### On a hosted box, where there is no HDD

The three-tier shape above assumes hardware you can touch. On a VPS the local
disk tier has no obvious equivalent, and the economics invert: at home the fast
restore tier is a one-off EUR 20 drive, hosted it is a recurring bill.

What each tier is actually *for*, so it can be substituted:

| Tier | Purpose | Home | Hosted equivalent |
|---|---|---|---|
| Primary | the live library | NVMe in the box | VPS disk, or attached block volume |
| Fast restore | fix your own mistakes cheaply | USB HDD | attached block volume, or a Storage Box |
| Offsite | survive total loss of the first two | object storage | object storage **at a different provider** |

**The block-volume option.** Most providers sell volumes you can attach to the
instance (Hetzner ~EUR 0.044/GB/month, so ~EUR 11/month for 250 GB). Mount it,
point a local restic repo at it, and you have the fast tier: restores at disk
speed, no egress charge.

But be clear about what it does and does not protect against. It survives a
bad `rm`, a broken import, a corrupted library — the overwhelmingly likely
failures. It does **not** survive the provider losing the region, suspending
the account, or a compromise of the instance that reaches the mounted volume.
It is the same room, and the room is now someone else's.

**The cheaper middle tier.** A Storage Box or similar (Hetzner from ~EUR
6.49/month for 1 TB, restic over SFTP) is often better value than a block
volume at these sizes, and sits outside the instance. Slower than a local
disk, much faster than pulling from object storage across the internet.

**Then the offsite copy must be a different provider.** At home, "offsite"
means "not this building". On a VPS, two repositories at the same provider
share an account, a billing relationship and a control plane — which is a
single point of failure for the exact events the offsite copy exists to
survive. Backblaze B2 plus a Hetzner instance, or vice versa.

**Minimum viable hosted setup**, if the budget only stretches to two copies:

```
VPS disk (primary)  ──►  object storage at a different provider (restic)
```

Two copies, one offsite, no fast tier. Every restore is network-bound — the
measured 5-6 hours for 250 GB. That is a real downgrade in recovery time but
it still survives everything that actually destroys libraries. **Do not drop
the offsite copy to fund a faster one.**

Two things that change on hosted:

- **Egress is the whole cost model.** B2's free egress up to 3x stored data
  matters more when you have no local copy — every restore and every test comes
  down the wire. Check egress pricing before storage pricing.
- **Bandwidth caps and upload time.** The first backup of 250 GB from a
  residential connection took ~7 hours; from a datacentre it is minutes. That
  cuts the other way for restores home to a laptop.

### Testing the restore

`restic check` verifies repository structure. It is not a restore test.

```bash
restic restore <snapshot> --target /scratch --include '<path>'
sha256sum /scratch/<path> /<original>
```

Pick files that stress the path: a multi-GB one, a RAW, a filename with
non-ASCII characters, and **the application's database dump**. Photo files
restored without the database produce an undated library with no albums and no
face groupings — the database has to be in the backup set.

**Record the throughput.** Measured here: 14.9 GB in 24 minutes, so a 200 GB
restore is a 5-6 hour job. That number belongs in the recovery document; it is
the difference between "I'll restore over lunch" and "this is an overnight
job".

Then **write the recovery document and keep it somewhere other than this
machine.** A recovery doc that only exists on the dead server is theatre.
`scripts/RECOVERY.md.template` is the one used here.

---

## Reference: failure modes

Each entry is collapsed. Symptom first, since most of these present as
something other than what they are. Skip unless something is behaving oddly.

<details>
<summary><b>Inode exhaustion</b> — <code>ENOSPC</code> while <code>df -h</code> shows hundreds of GB free</summary>

- **Detection** &nbsp;`df -i`. No other space check reveals it.
- **Cause** &nbsp;`mkfs.ext4 -T largefile4` allocates one inode per 4 MB — 122,112 on a 476 GB volume. Photo applications generate 2+ derivatives per asset; measured 55,098 thumbnails + 53,589 previews for ~26,000 assets, exhausting the table with 166 GB free.
- **Fix** &nbsp;None in place. ext4 fixes the inode count at mkfs; `resize2fs` grows blocks, never inodes. Full reformat and restore.
- **Prevention** &nbsp;Take the ext4 default, or `-i 32768`. Size for the *file count* — determined by application-generated derivatives, not by the size of what you are storing. Run `df -i` on the empty filesystem immediately after mkfs, while fixing it is free.

</details>

<details>
<summary><b>Stale UUID after mkfs</b> — boot drops to emergency mode, days later</summary>

- **Detection** &nbsp;`lsblk -no UUID <dev>` against `/etc/fstab`; `findmnt --verify --verbose` validates without rebooting.
- **Cause** &nbsp;`mkfs` assigns a new filesystem UUID. A volume mounted by UUID without `nofail` blocks boot once the UUID no longer resolves.
- **Why it hides** &nbsp;The failure surfaces at the next reboot, which may be weeks after the disk operation that caused it.

</details>

<details>
<summary><b>Mount option asymmetry</b> — app starts against an empty directory and reports the library missing</summary>

Primary data and backup volumes need opposite treatment:

```fstab
UUID=<data>    /data        ext4  defaults,noatime                                    0 2
UUID=<backup>  /mnt/backup  ext4  defaults,noatime,nofail,x-systemd.device-timeout=30 0 2
```

- **No `nofail` on primary data** &nbsp;If the volume is absent, failing the boot is safer than starting the application against an empty mountpoint.
- **`nofail` on backup volumes** &nbsp;A missing backup disk must never block a boot.

</details>

<details>
<summary><b>Provider spend cap</b> — first full upload aborts partway; incrementals never hit it</summary>

- **Symptom** &nbsp;`Cannot upload files, storage cap exceeded`
- **Cause** &nbsp;Object storage accounts commonly ship with a default cap sized to the free tier.
- **Why it hides** &nbsp;Only the first full upload approaches the cap. A small smoke test passes, and the cap surfaces months later on an unattended run.
- **Prevention** &nbsp;Raise storage *and* transaction caps before the first backup. Class B/C API calls are capped separately and a first backup makes many.

</details>

<details>
<summary><b>Secondary DNS defeats split-horizon</b> — intermittent upload failures with <b>no server-side log entry</b></summary>

Two independent conditions combine:

1. Uploads traversing a proxy with a request body limit (Cloudflare's free plan caps at 100 MB) are rejected **at the edge**. The request never reaches the origin, so nothing is logged.
2. DHCP handing out a local resolver as primary **and** a public resolver as secondary. Clients do not treat secondaries as failover-only — they query both in parallel or at random, so roughly half of lookups take the public path.

- **Detection** &nbsp;The absent log entry is the signal. Compare `dig +short A <host> @<local-resolver>` against `dig +short A <host>`.
- **Fix** &nbsp;Clear the secondary DNS entry, or point it at the same local resolver.
- **Note** &nbsp;A bare IP as a client-side "local URL" does not work — reverse proxies route on Host header, and no public CA issues certificates for private addresses.

</details>

<details>
<summary><b>Deduplication has three classes</b> — only one is safe to automate</summary>

| Class | Detection | Automate |
|---|---|---|
| Byte-identical, same filename | group by exact size, confirm by full SHA-256 | yes |
| Byte-identical, **different** filename | same | **no** — a naming decision |
| Visually identical, different bytes | ML embedding comparison | **no** |

- **The trap** &nbsp;Automated survivor selection in class 2 discards meaningful filenames. Observed: keeping `New folder/PAROS-6.jpg` while deleting `PAROS/PAROS-120.jpg`. Restricting to same-basename pairs cost 1.5% of recoverable bytes and removed every judgement call.
- **Class 3** &nbsp;Created by Takeout re-encoding. Checksums cannot detect it.
- **Verification** &nbsp;Compare the set of *distinct content hashes* before and after, not file counts: `files 8713 → 7672   distinct content 7286 → 7286   UNIQUE LOST: 0`
- **Never delete whole folders** &nbsp;Observed: four of five folders that appeared fully redundant still held unique files.

</details>

<details>
<summary><b>Takeout metadata lives in sidecars</b> — entire library dated to the import date</summary>

- **Cause** &nbsp;Takeout strips or mangles EXIF. Capture times, GPS and album membership sit in `.json` sidecars — 12,112 of them in a 98 GB export.
- **Fix** &nbsp;Use [`immich-go`](https://github.com/simulot/immich-go), which reads sidecars and recreates albums.
- **Also** &nbsp;Exports expire (~1 week). Verify each zip opens as an archive rather than checking file size. Watch for browser artefacts — an orphaned `Unconfirmed NNNN.crdownload` byte-identical to a completed part consumed 48 GB undetected.

</details>

<details>
<summary><b>Container formats defeat extension-based inventory</b> — files present at source, absent after a "clean" migration</summary>

- **Cause** &nbsp;An extension census counts an archive as one file. Observed: three independent inventories missed 7 ZIP files containing 1,678 JPEGs, of which 31 existed nowhere else.
- **Prevention** &nbsp;Enumerate archive contents during inventory. "Accounted for" must be provable per-file.

</details>

<details>
<summary><b>Album membership ≠ timeline visibility</b> — bulk imports bury the months they were shot in</summary>

An album is a view, not a location. Assets remain in the main timeline regardless of album membership.

Browsable-but-not-in-timeline requires album membership **plus** archived visibility. Typical split: finished films and edited photos on the timeline; raw clips, camera negatives and bulk trip footage in an album, archived.

</details>

<details>
<summary><b>Per-user deduplication</b> — shared photos stored twice</summary>

The uniqueness constraint is typically `(ownerId, checksum)`. The same asset in two accounts occupies disk twice.

Shared material — weddings, family trips — belongs in one library with shared albums. Separate accounts suit genuinely separate content. **This decision must precede import**; changing it later means re-importing.

</details>

<details>
<summary><b>RAW/JPEG stacking requires co-location</b> — stacking silently applies to almost nothing</summary>

Stacking typically matches on basename **within the same directory**. Photographers commonly deliver negatives in a separate directory tree, so it applies to almost none of the pairs — observed 18 of 697.

Separate `(RAW)` albums are the reliable alternative.

</details>

<details>
<summary><b>Transcoding is irreversible and order-dependent</b></summary>

Finished exports from video editors commonly run at 4x the necessary bitrate (32 Mbit/s for 1080p). Action cameras write a fixed high bitrate regardless of content.

Measured: **133.7 GB → 38.2 GB (71%), 774 files, zero failures, 3h22m** with hardware HEVC. Hardware vs software on identical input: 29.5s vs 140s, **identical output size**.

- **Sequence** &nbsp;Transcode only after the originals are in a verified backup. This converts a bad batch from data loss into a restore.
- `.part` as a temp extension breaks ffmpeg — it cannot infer a container from an unknown extension and refuses to guess. Pass `-f mp4`.
- Uncompressed PCM audio can exceed the HEVC video stream. Re-encode to AAC rather than `-c:a copy`. Observed 28 MB → 22 MB.
- Verify the output directory is writable **before** the batch. A silent `mkdir` failure produced 783 identical errors.
- Compare `ffprobe` duration before deleting any original.
- `touch -r` the source onto the output — timestamps carry the chronology.
- Skip assets already in a modern codec; re-encoding is generational loss.

</details>

<details>
<summary><b>Scheduler success is not backup success</b> — symptom: <b>none</b></summary>

The scheduler reports healthy, jobs are queued with plausible next-run times, and no usable backup is produced.

- **Cause 1 — credential placeholders not expanded.** A config accepted a `$VARIABLE` reference the tool passed through literally. Every task failed for two days while the UI showed queued jobs throughout.
- **Cause 2 — ownership mismatch.** A scheduler running as root wrote repository objects the operator account could not read. Backups succeeded; `restic snapshots` from a shell silently *ignored* them:

  ```
  Load(<snapshot/…>) failed: permission denied
  Ignoring "…": failed to load snapshot
  ```

  The documented recovery path is raw restic from a shell. A repository readable only by a container that may not exist during a disaster is not a recovery path.

- **Prevention** &nbsp;After configuring any scheduler, confirm the first automated run produced a snapshot **readable by the account that would perform a recovery**. Verify the claim, not a proxy for it.

</details>

<details>
<summary><b>Unsafe sequences of safe steps</b> — data and its only source destroyed together</summary>

Individual operations can each be safe while their sequence is not.

- Deleting a verified-imported source archive: safe. Moving the library to another volume: safe. Both in sequence: one failed `rsync` destroys the data and its only source.
- Parking 112 GB on a root volume with 13 GB remaining "fits" — but Kubernetes' `nodefs.available` eviction threshold defaults to 10% of the volume, triggering cluster-wide pod eviction.

**Rule** — before any destructive step, enumerate every copy of the affected data and confirm at least two survive *that step*. Check resource headroom against the threshold that triggers action, not against zero.

</details>

---

## Scripts

`scripts/` contains the tooling, with the guards above enforced rather than
documented.

| | |
|---|---|
| `prep-disk.sh` | guarded `mkfs` — refuses wrong device, LVM, mounted fs, unexpected size. Default inode ratio |
| `restore-test.sh` | restores a deliberate spread (largest file, RAW, non-ASCII path, DB dump) and checksums against originals; reports throughput |
| `dedupe-scan.sh` | size-group, then full SHA-256 within collisions only |
| `dedupe-apply.py` | same-basename only, never deletes a chosen keeper, prefer-path ranking. Dry-run by default |
| `video-survey.py` | codec/bitrate census with predicted output size, before committing to a batch |
| `transcode-batch.sh` | duration-verified, resumable, mtime-preserving, sources never modified |
| `RECOVERY.md.template` | the recovery document, parameterised |

## The assistant

`skill/` contains a Claude Code skill implementing the whole workflow as a
gated sequence. Every destructive operation is preceded by an explicit
copy-count check.

See [`skill/README.md`](skill/README.md).

---

## Licence

MIT.
