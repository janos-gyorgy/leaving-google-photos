# Storage

## Filesystem sizing — take the defaults

The failure this exists to prevent:

```
mkfs.ext4 -m 0 -T largefile4 -L data /dev/nvme0n1p1
```

`-T largefile4` allocates **one inode per 4 MB**. On a 476 GB volume that is
122,112 inodes total. Photo applications generate two or more derivatives per
asset — measured: 55,098 thumbnails and 53,589 previews for ~26,000 assets —
exhausting the table at **100% inode usage with 166 GB free in `df -h`**.

The symptom is `ENOSPC: no space left on device` from an application, while
every space check looks healthy. Only `df -i` reveals it.

**ext4 fixes the inode count at mkfs time.** `resize2fs` grows blocks, never
inodes. The only fix is a full reformat and restore.

### Rules

- Take the ext4 default (1 inode per 16 KB), or `-i 32768` if you want fewer.
- **Size for the file count, not the file sizes** — and the count is decided by
  the application's derived data, not by what you think you are storing.
- After tuning for one resource, immediately check the one you tuned away
  from. Run `df -i` on the empty filesystem, while fixing it is still free.
- Announce any non-default flag to the human before running it.

## Mount options

Two mounts, opposite treatment, and the asymmetry is deliberate:

```fstab
UUID=<data>    /data        ext4  defaults,noatime                  0 2
UUID=<backup>  /mnt/backup  ext4  defaults,noatime,nofail,x-systemd.device-timeout=30  0 2
```

- **No `nofail` on the primary data volume.** If the photo disk is missing the
  boot should fail loudly, not come up with the application starting against an
  empty directory and concluding the library vanished.
- **`nofail` on the backup volume.** A missing backup disk must never block a
  boot.

## After any mkfs: the UUID changes

`mkfs` assigns a **new filesystem UUID**. A stale UUID in `/etc/fstab` on a
volume without `nofail` drops the next boot into emergency mode — days later,
disconnected from its cause.

```bash
lsblk -no UUID /dev/sdX1     # the real one
grep /data /etc/fstab        # what fstab believes
sudo systemctl daemon-reload
findmnt --verify --verbose   # proves it without rebooting
```

## Moving data between filesystems

- NTFS cannot hold Unix ownership. Record it first and reapply after:
  `find . -printf '%m\t%u\t%g\t%p\n' > ownership.tsv`
- Verify by **file count and total bytes in both directions**, then checksum.
- `umount` force-kills processes holding the mount, including deliberately
  suspended ones.
