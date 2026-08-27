#!/usr/bin/env bash
# Prepare a blank disk as a single ext4 volume, with identity guards.
#
#   sudo ./prep-disk.sh /dev/sdX /mnt/point            # dry run
#   sudo ./prep-disk.sh /dev/sdX /mnt/point ERASE      # do it
#
# Refuses to run unless the target is what you think it is. The checks matter
# more than the mkfs: a wrong device here is unrecoverable.
#
# Inode ratio is left at the ext4 DEFAULT deliberately. `-T largefile4` caps a
# 476GB volume at 122k inodes; photo applications generate 2+ derivative files
# per asset and exhaust that with hundreds of GB still free. ext4 cannot add
# inodes after mkfs.
set -euo pipefail

DEV="${1:?usage: $0 <device> <mountpoint> [ERASE]}"
MNT="${2:?usage: $0 <device> <mountpoint> [ERASE]}"
CONFIRM="${3:-}"
NOFAIL="${NOFAIL:-yes}"     # set NOFAIL=no for a PRIMARY data volume

die(){ echo "FAIL: $*" >&2; exit 1; }

echo "=== identity checks on $DEV ==="
[ -b "$DEV" ] || die "$DEV is not a block device"

# never the disk holding root
ROOTSRC=$(findmnt -no SOURCE / | sed 's/\[.*//')
ROOTDISK=$(lsblk -no PKNAME "$(readlink -f "$ROOTSRC")" 2>/dev/null | head -1 || true)
[ -n "$ROOTDISK" ] && [ "/dev/${ROOTDISK}" = "$DEV" ] && die "$DEV holds the root filesystem"
case "$(basename "$DEV")" in "$ROOTDISK"*) die "$DEV is part of the root disk";; esac

# nothing mounted from it
lsblk -no MOUNTPOINT "$DEV" | grep -q . && { lsblk "$DEV"; die "something on $DEV is mounted"; }

# no LVM / LUKS members
lsblk -no FSTYPE "$DEV" | grep -qiE 'LVM2|crypto' && { lsblk -f "$DEV"; die "$DEV carries LVM or LUKS"; }

SIZE=$(blockdev --getsize64 "$DEV")
echo "  device : $DEV"
echo "  model  : $(cat /sys/block/$(basename "$DEV")/device/model 2>/dev/null | tr -s ' ')"
echo "  size   : $((SIZE/1000000000)) GB"
echo "  bus    : $(lsblk -no TRAN "$DEV" | head -1)"
echo "  current layout:"; lsblk -f "$DEV" | sed 's/^/    /'

if [ "$CONFIRM" != "ERASE" ]; then
  echo; echo "Dry run — nothing changed. Re-run with ERASE as the third argument."
  exit 0
fi

echo "=== partitioning ==="
wipefs -a "$DEV"
sgdisk --zap-all "$DEV"
sgdisk -n 1:0:0 -t 1:8300 "$DEV"
partprobe "$DEV"; sleep 3
PART="${DEV}1"; [[ "$DEV" == *nvme* ]] && PART="${DEV}p1"

echo "=== mkfs.ext4 (default inode ratio, deliberately untuned) ==="
mkfs.ext4 -F -m 0 "$PART"
tune2fs -l "$PART" | grep -iE '^Inode count|^Block count' | sed 's/^/  /'

echo "=== mount + fstab ==="
mkdir -p "$MNT"
UUID=$(blkid -s UUID -o value "$PART")
OPTS="defaults,noatime"
# nofail on BACKUP volumes: a missing backup disk must never block boot.
# NO nofail on PRIMARY data: the application would start against an empty
# directory and report the library as missing. Failing the boot is safer.
[ "$NOFAIL" = "yes" ] && OPTS="$OPTS,nofail,x-systemd.device-timeout=30"
sed -i "\|[[:space:]]$MNT[[:space:]]|d" /etc/fstab
echo "UUID=$UUID  $MNT  ext4  $OPTS  0  2" >> /etc/fstab
systemctl daemon-reload
mount "$MNT"

echo "=== done ==="
df -h "$MNT" | tail -1 | sed 's/^/  /'
df -i "$MNT" | tail -1 | sed 's/^/  /'
grep "$MNT" /etc/fstab | sed 's/^/  /'
# mkfs assigns a NEW uuid; a stale fstab entry on a no-nofail volume drops the
# next boot into emergency mode, days later and disconnected from the cause.
findmnt --verify --verbose 2>&1 | tail -3 | sed 's/^/  /'
