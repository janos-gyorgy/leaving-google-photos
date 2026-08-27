# The assistant

A Claude Code skill that walks the migration with you: it interviews you about
your disks, your export and your budget, then executes.

It is built as **a gate rather than a wizard**. Every destructive operation is
preceded by an explicit copy-count check, and it refuses to proceed when fewer
than two copies would survive.

## Install

Copy `skill/` into your Claude Code skills directory:

```bash
cp -r skill ~/.claude/skills/leaving-google-photos
```

Then ask Claude to help you move off Google Photos, or invoke it by name.

## What it does

| Phase | |
|---|---|
| 0 | Interview — hardware, budget, what is single-copy |
| 1 | Inventory, per-file — including inside containers |
| 2 | Storage — filesystem defaults, mount asymmetry |
| 3 | **Backup, before import** |
| 4 | Import — sidecar dates, albums, account model |
| 5 | Dedup — only the safe kind, automatically |
| 6 | Transcode — after backup, never before |
| 7 | Schedule, then prove the first run worked |

## What it will not do

- Proceed when it cannot name two surviving copies
- Delete files whose only distinguishing feature is a different filename
- Transcode anything that is not already backed up
- Claim a backup works because a scheduler accepted its config

## Files

```
SKILL.md              the gate, the phases, the ordering rules
reference/costs.md    the honest arithmetic, done before any work
reference/storage.md  filesystem sizing, mount options, UUID traps
reference/backup.md   two repos, key custody, the restore test
reference/import.md   Takeout sidecars, tunnels, DNS, account model
reference/transcode.md ffmpeg specifics and the safety rules
```
