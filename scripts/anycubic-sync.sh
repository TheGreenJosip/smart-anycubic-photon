#!/usr/bin/env bash
set -euo pipefail

G="/sys/kernel/config/usb_gadget/${GADGET_NAME:-piusb}"
IMG="${IMG_PATH:-/piusb/usb_share.img}"
MNT="${MOUNTPOINT:-/mnt/usb_share}"
STAGING="${STAGING_DIR:-/srv/anycubic_upload}"

LOCK="/run/anycubic-sync.lock"
exec 9>"$LOCK"
flock -n 9 || exit 0

log(){ echo "[anycubic-sync] $*"; }

detach(){ log "Detaching gadget"; echo "" > "$G/UDC" || true; sleep 2; }
attach(){ local udc; udc="$(ls /sys/class/udc | head -n 1)"; log "Attaching gadget ($udc)"; echo "$udc" > "$G/UDC"; sleep 2; }

mount_img(){ mkdir -p "$MNT"; mountpoint -q "$MNT" || mount -o loop,uid=1000,gid=1000,umask=002 "$IMG" "$MNT"; }
umount_img(){ if mountpoint -q "$MNT"; then sync; umount "$MNT"; fi; }

# Build file list from EXT_GLOBS
shopt -s nullglob
FILES=()
for g in ${EXT_GLOBS:-"*.pwmx *.PWMX *.pmwx *.PMWX"}; do
  FILES+=( "$STAGING"/$g )
done
shopt -u nullglob

[ ${#FILES[@]} -gt 0 ] || exit 0

log "Processing ${#FILES[@]} file(s)"
detach
trap 'umount_img || true; attach || true' ERR

mount_img
for f in "${FILES[@]}"; do
  base="$(basename "$f")"
  log "Copying $base"
  cp -f "$f" "$MNT/$base"
  sync
  rm -f "$f"
done
umount_img
attach
log "Done"