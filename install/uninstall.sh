#!/usr/bin/env bash
set -euo pipefail

echo "Stopping services..."
sudo systemctl disable --now anycubic-watch.service 2>/dev/null || true
sudo systemctl disable --now usb-gadget.service 2>/dev/null || true

echo "Removing systemd units..."
sudo rm -f /etc/systemd/system/usb-gadget.service
sudo rm -f /etc/systemd/system/anycubic-watch.service
sudo rm -rf /etc/systemd/system/usb-gadget.service.d
sudo rm -rf /etc/systemd/system/anycubic-watch.service.d
sudo systemctl daemon-reload

echo "Removing scripts..."
sudo rm -f /usr/local/sbin/usb-gadget.sh
sudo rm -f /usr/local/sbin/anycubic-sync.sh
sudo rm -f /usr/local/sbin/anycubic-watch.sh

echo "Removing sudoers drop-in..."
sudo rm -f /etc/sudoers.d/anycubic-sync

echo "Leaving image and staging dir in place:"
echo "  /piusb/usb_share.img"
echo "  /srv/anycubic_upload"
echo "Uninstall complete."