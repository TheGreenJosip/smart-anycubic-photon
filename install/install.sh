#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "${ROOT_DIR}/scripts/lib.sh"

require_root
load_config "${ROOT_DIR}/install/config.env"

require_cmd apt-get
require_cmd sed
require_cmd tee
require_cmd systemctl
require_cmd nmcli
require_cmd inotifywait
require_cmd mkfs.vfat
require_cmd dd

log "Installing packages..."
apt-get update
apt-get install -y samba inotify-tools dosfstools util-linux

BOOT_DIR="/boot"
[ -d /boot/firmware ] && BOOT_DIR="/boot/firmware"
CFG="${BOOT_DIR}/config.txt"
CMDLINE="${BOOT_DIR}/cmdline.txt"

log "Ensuring dwc2 peripheral overlay is enabled (in [all] section)..."
# Remove any existing dwc2 lines (we'll add a clean one)
sed -i '/^dtoverlay=dwc2/d' "$CFG"
sed -i '/^#dtoverlay=dwc2/d' "$CFG"

# Ensure [all] exists; append if missing
if ! grep -q '^\[all\]' "$CFG"; then
  echo "" >> "$CFG"
  echo "[all]" >> "$CFG"
fi

# Add dwc2 peripheral under [all] (append right after [all])
awk -v ins="dtoverlay=dwc2,dr_mode=peripheral" '
  BEGIN{added=0}
  /^\[all\]/{print; if(!added){print ins; added=1; next}}
  {print}
  END{if(!added){print "[all]"; print ins}}
' "$CFG" > /tmp/config.txt.$$ && mv /tmp/config.txt.$$ "$CFG"

log "Removing modules-load=dwc2 from cmdline (not supported on some builds)..."
sed -i 's/ *modules-load=dwc2//g' "$CMDLINE"

log "Ensuring dwc2 loads via systemd modules-load..."
echo "dwc2" > /etc/modules-load.d/dwc2.conf

if [ "${SET_STATIC_IP:-false}" = "true" ]; then
  log "Configuring static IP via nmcli on ${NM_CON_NAME}..."
  nmcli -t -f NAME con show | grep -qx "${NM_CON_NAME}" || die "NM connection '${NM_CON_NAME}' not found."
  nmcli con mod "${NM_CON_NAME}" ipv4.method manual
  nmcli con mod "${NM_CON_NAME}" ipv4.addresses "${STATIC_IP_CIDR}"
  nmcli con mod "${NM_CON_NAME}" ipv4.gateway "${STATIC_GW}"
  nmcli con mod "${NM_CON_NAME}" ipv4.dns "${STATIC_DNS}"
  nmcli con mod "${NM_CON_NAME}" ipv6.method ignore
  nmcli con down "${NM_CON_NAME}" || true
  nmcli con up "${NM_CON_NAME}"
fi

log "Creating image if missing..."
mkdir -p "${IMG_DIR}" "${MOUNTPOINT}"
if [ ! -f "${IMG_PATH}" ]; then
  dd if=/dev/zero of="${IMG_PATH}" bs=1M count="${IMG_SIZE_MB}" status=progress
  mkfs.vfat -F 32 -n "${IMG_LABEL}" "${IMG_PATH}"
fi

log "Ensuring image is NOT auto-mounted via fstab..."
if grep -qF "${IMG_PATH}" /etc/fstab; then
  sed -i "s|^\\(${IMG_PATH}\\s\\+\\)|#\\1|g" /etc/fstab
fi

log "Installing scripts to /usr/local/sbin..."
install -m 0755 "${ROOT_DIR}/scripts/usb-gadget.sh" /usr/local/sbin/usb-gadget.sh
install -m 0755 "${ROOT_DIR}/scripts/anycubic-sync.sh" /usr/local/sbin/anycubic-sync.sh
install -m 0755 "${ROOT_DIR}/scripts/anycubic-watch.sh" /usr/local/sbin/anycubic-watch.sh

log "Writing environment file for services..."
cat > /etc/default/anycubic-usb <<EOF
IMG_PATH="${IMG_PATH}"
IMG_LABEL="${IMG_LABEL}"
MOUNTPOINT="${MOUNTPOINT}"
STAGING_DIR="${STAGING_DIR}"
GADGET_NAME="${GADGET_NAME}"
GADGET_SERIAL="${GADGET_SERIAL}"
GADGET_MANUFACTURER="${GADGET_MANUFACTURER}"
GADGET_PRODUCT="${GADGET_PRODUCT}"
EXT_GLOBS="${EXT_GLOBS}"
EOF

log "Installing systemd units..."
install -m 0644 "${ROOT_DIR}/systemd/usb-gadget.service" /etc/systemd/system/usb-gadget.service
install -m 0644 "${ROOT_DIR}/systemd/anycubic-watch.service" /etc/systemd/system/anycubic-watch.service

# Inject EnvironmentFile into services (so scripts get config)
for svc in usb-gadget anycubic-watch; do
  mkdir -p "/etc/systemd/system/${svc}.service.d"
  cat > "/etc/systemd/system/${svc}.service.d/override.conf" <<EOF
[Service]
EnvironmentFile=/etc/default/anycubic-usb
EOF
done

log "Configuring Samba..."
mkdir -p "${STAGING_DIR}"
chown "${SMB_USER}:${SMB_USER}" "${STAGING_DIR}"
chmod 775 "${STAGING_DIR}"

# Render smb.conf from template
TPL="${ROOT_DIR}/samba/smb.conf.template"
sed \
  -e "s|{{SMB_SHARE_NAME}}|${SMB_SHARE_NAME}|g" \
  -e "s|{{STAGING_DIR}}|${STAGING_DIR}|g" \
  -e "s|{{SMB_USER}}|${SMB_USER}|g" \
  "$TPL" > /etc/samba/smb.conf

systemctl restart smbd

log "Allowing ${SMB_USER} to run sync without password..."
cat > /etc/sudoers.d/anycubic-sync <<EOF
${SMB_USER} ALL=(root) NOPASSWD: /usr/local/sbin/anycubic-sync.sh
EOF
chmod 440 /etc/sudoers.d/anycubic-sync

log "Enabling services..."
systemctl daemon-reload
systemctl enable --now usb-gadget.service
systemctl enable --now anycubic-watch.service

log "Install complete."
log "Next:"
log "  1) Reboot: sudo reboot"
log "  2) Set Samba password: sudo smbpasswd -a ${SMB_USER}"
log "  3) Verify: docs/verification.md"