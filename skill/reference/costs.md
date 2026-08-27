# What it actually costs

Do this arithmetic with the person before any work starts. If the answer is
"no saving", say so plainly — they may still want it, for reasons that are
not financial.

## Storage, measured

At ~250 GB on Backblaze B2 ($6.95/TB/month as of Aug 2026):

| | |
|---|---|
| Storage | ~$1.75/month |
| Egress | free up to 3x stored — **a full restore costs $0** |
| Minimum fee | none on pay-as-you-go |

The free egress matters more than the rate. The same restore from S3 would
cost about $23 at $0.09/GB. A backup you can't afford to test isn't a backup.

## Against Google

| | 5 years |
|---|---|
| Google One 100 GB | ~EUR 100 |
| Used 512 GB drive + B2 | ~EUR 80 + ~EUR 30 |

**A wash.** The comparison only favours self-hosting on larger plans. Check
which plan they are actually on, not which one they might grow into.

## Cheaper providers

Storj and IDrive e2 sit around $4/TB — roughly EUR 8/year less. For
irreplaceable data, optimise for "restores correctly in five years", not for
30% off. Recommend the boring option with the most-trodden restore path.

## Why not cold storage

Glacier Deep Archive and equivalents are 5-6x cheaper and **architecturally
incompatible with restic**, which reads pack index metadata on every
operation. Cold tiers need hours of thawing and charge retrieval fees to serve
it.

Using them means dropping restic for plain `rclone` and losing dedup,
snapshots and cheap verification — to save ~EUR 20/year on backups you then
cannot test. Do not recommend this.

## The honest framing

The reasons that hold up:

- The library is not one account suspension from being gone.
- Provider tier jumps get steeper as a family grows.
- Any tool can be pointed at your own files.

The reason that does not: "it's cheaper."
