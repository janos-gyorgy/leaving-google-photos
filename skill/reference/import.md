# Import

## Google Takeout

- The export **expires** — usually about a week. Check the date first.
- It arrives split into multi-GB zips. Verify each opens as an archive
  (reads the central directory) rather than just checking file sizes.
- **Dates live in `.json` sidecars.** Takeout strips or mangles EXIF; the real
  capture times, GPS and album membership are in sidecar files — one real
  export had 12,112 of them. Drag the folders in manually and a decade of
  photos lands dated the day you unzipped it.
  Use [`immich-go`](https://github.com/simulot/immich-go), which reads them and
  can recreate albums.
- **Watch for browser leftovers.** One real export left an orphaned
  `Unconfirmed NNNN.crdownload` byte-identical to a completed part — 48 GB of
  nothing, quietly filling the disk.

## Upload path

If the server sits behind a proxy or tunnel, check the **request body limit**.
Cloudflare's free plan caps at 100 MB, so large videos are rejected *at the
edge* — the request never reaches the origin and **nothing is logged**. The
symptom is client-side upload errors with no server-side trace.

Import over the LAN, or fix DNS so local clients resolve the service locally.

### The secondary-DNS trap

Split-horizon DNS only works if clients use *only* the local resolver. A
router handing out `192.168.x.x` as primary **and** `1.1.1.1` as secondary
defeats it: clients query both in parallel or at random, so roughly half of
lookups take the public path. Failure is intermittent and looks like nothing.

Clear the secondary, or point it at the same local resolver.

## Account model — decide before importing

Deduplication is usually **per-user**: the unique constraint is
`(ownerId, checksum)`. The same photo in two accounts is stored **twice**.

So for shared material — a wedding, family trips — one library with shared
albums stores one copy; separate accounts store two. Per-person accounts make
sense for genuinely separate content (each person's phone), not for shared
history.

Ask before importing. Changing it afterwards means re-importing.

## Albums and the timeline

**An album is a view, not a location.** Adding an asset to an album does not
remove it from the main timeline.

For "browsable but not in the scroll" you need album membership **plus**
archived visibility. Without it, 700 action-camera fragments bury the month
they were shot in.

Typical arrangement:

- finished films, edited photos → timeline
- raw clips, camera negatives, bulk trip footage → album + archived

## RAW files

Check whether RAWs pair with JPEGs by basename. If they do, importing both
doubles the tiles for the same image.

Stacking usually requires both files in the **same folder** — photographers
often deliver negatives in a separate directory, so stacking silently applies
to almost none of them. Check before relying on it; separate `(RAW)` albums
are the reliable alternative.
