# Backup

## Two independent repositories

```
local   /mnt/backup/restic                    fast restore, no egress
cloud   s3:https://<endpoint>/<bucket>        fire, theft, the building
```

**Not one copied to the other.** `restic copy` chains propagate a corrupt
repository to the offsite copy — the exact failure the offsite copy exists to
survive. Two repos sharing only a password cost double the chunking work
(trivial at these sizes) and buy independent failure domains.

## Key custody — the loop that kills restores

restic encrypts client-side. Lose the password and both copies are permanently
unreadable.

The obvious place to store it is a password manager. If that password manager
**runs on the machine being backed up**, you have built a loop: recovering the
machine needs the password, and the password died with the machine.

**It must exist somewhere else.** Printed, on a phone, anywhere off-box.

If it is going on paper, generate words rather than base64 — a single
mistranscribed character makes the backup unreadable, and `0`/`O` and `l`/`1`
are not friends at 2am.

## The first backup is where the surprises are

- **Provider spend caps.** New accounts often carry a default cap sized to the
  free tier. It only ever bites on the initial full upload; a 1 GB smoke test
  sails through and the cap surfaces months later, unattended.
- **Duration.** Measure it. One real run: 200 GiB in 7h05m. Incrementals
  afterwards are minutes.
- **Locks.** A killed run leaves an exclusive lock and every later operation
  refuses to start. Check whether the PID is actually alive before
  `restic unlock` — never unlock a running backup.

## The restore test

`restic check` verifies structure. It is not a restore test.

```bash
restic restore <snap> --target /scratch --include '<a real file>'
sha256sum /scratch/<path> /<original path>     # must match
```

Pick files that stress the path: a multi-GB one, a RAW, a file with
non-ASCII characters in its name, and the application's database dump.

**Record the throughput.** If 14.9 GB takes 24 minutes, a 200 GB restore is a
5-6 hour job. That number belongs in the recovery doc — it is the difference
between "I'll restore over lunch" and "this is an overnight job".

## Recovery doc

Write it **after** the restore test so every command in it is one you actually
ran. Then put it somewhere other than the machine.

It must assume the reader has nothing but the repo password and a browser:

1. What you need before you can do anything
2. How to confirm the data is still there
3. Stale lock handling — "backups mysteriously stopped" is a real 3am symptom
4. Restore everything, with the measured duration
5. Restore from the local disk instead (faster, works offline)
6. Application-specific restore — **including the database.** Photos without
   the DB restore as an undated pile with no albums or faces
7. Disk layout and mount options
8. Repository repair
9. **What this does not cover**

## Scheduling

An unscheduled backup is a chore someone forgets.

Whatever runs it, **watch the first automated run and confirm it produced a
snapshot**. Two observed causes that a healthy-looking UI did not surface:

- Credential placeholders that the tool did not expand. Every task failed for
  two days; the scheduler looked healthy because it was queueing jobs happily.
- The scheduler running as root, writing repository files the operator account
  could not read. Backups succeeded; `restic snapshots` from a shell silently
  *ignored* them. It would have been discovered during a recovery.

**Verify the thing being claimed, not a proxy for it.** A stored config is not
a working backup.
