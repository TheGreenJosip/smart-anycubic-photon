#!/usr/bin/env bash
set -euo pipefail

# This script is installed to /usr/local/sbin/usb-gadget.sh by install.sh
# It expects variables substituted by install.sh (or exported env).

IMG="${IMG_PATH:-/piusb/usb_share.img}"
G="/sys/kernel/config/usb_gadget/${GADGET_NAME:-piusb}"

modprobe libcomposite

# Detach if already bound
if [ -d "$G" ] && [ -f "$G/UDC" ]; then
  echo "" > "$G/UDC" || true
fi

mkdir -p "$G"

echo 0x1d6b > "$G/idVendor"
echo 0x0101 > "$G/idProduct"
echo 0x0200 > "$G/bcdUSB"
echo 0x0100 > "$G/bcdDevice"

mkdir -p "$G/strings/0x409"
echo "${GADGET_SERIAL:-PHOTONUSB-0001}"        > "$G/strings/0x409/serialnumber"
echo "${GADGET_MANUFACTURER:-ACB-PHOTON}"     > "$G/strings/0x409/manufacturer"
echo "${GADGET_PRODUCT:-PhotonMonoX WiFi USB}" > "$G/strings/0x409/product"

mkdir -p "$G/configs/c.1/strings/0x409"
echo "Mass Storage" > "$G/configs/c.1/strings/0x409/configuration"
echo 250           > "$G/configs/c.1/MaxPower"

mkdir -p "$G/functions/mass_storage.0"
echo 0 > "$G/functions/mass_storage.0/lun.0/cdrom"
echo 0 > "$G/functions/mass_storage.0/lun.0/ro"
echo 0 > "$G/functions/mass_storage.0/lun.0/nofua"
echo 1 > "$G/functions/mass_storage.0/lun.0/removable"
echo "${IMG_LABEL:-PHOTONUSB}" > "$G/functions/mass_storage.0/lun.0/inquiry_string"

[ -f "$IMG" ] || { echo "Missing image: $IMG" >&2; exit 1; }
echo "$IMG" > "$G/functions/mass_storage.0/lun.0/file"

ln -sf "$G/functions/mass_storage.0" "$G/configs/c.1/"

UDC="$(ls /sys/class/udc | head -n 1)"
echo "$UDC" > "$G/UDC"