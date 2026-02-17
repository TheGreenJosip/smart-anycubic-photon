# Troubleshooting

## Watcher not triggering / files stay in SMB share
1) Confirm Samba share points to the staging directory:
```bash
testparm -s | sed -n '/^\[anycubic\]/,/^\[/{p}'
ls -lah /srv/anycubic_upload
```

2) Confirm the watcher service is running:
```bash
systemctl status anycubic-watch.service --no-pager
journalctl -u anycubic-watch.service -n 200 --no-pager -l
```

3) Confirm inotify sees events (manual test):
```bash
inotifywait -m -e close_write -e moved_to --format '%e %f' /srv/anycubic_upload
```

4) Confirm the file extension is supported:
- Expected: `.pwmx` (Photon Mono X)
- The watcher matches: `*.pwmx|*.PWMX|*.pmwx|*.PMWX`

---

## anycubic-watch.service fails with 203/EXEC
This usually means the script is not executable or missing a shebang.

Check:
```bash
ls -l /usr/local/sbin/anycubic-watch.sh
head -n 3 /usr/local/sbin/anycubic-watch.sh | cat -A
file /usr/local/sbin/anycubic-watch.sh
```

Fix:
- Ensure first line is `#!/bin/bash`
- Ensure executable bit:
```bash
sudo chmod +x /usr/local/sbin/anycubic-watch.sh
```

---

## Printer shows no files / stops mounting
Most often FAT was dirty/corrupted due to concurrent access.

Rules:
- Never mount the image on the Pi while the gadget is attached to the printer.
- Always use the transaction (detach → mount → copy → unmount → attach).

Check filesystem (safe read-only):
```bash
echo "" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC >/dev/null
sleep 2
sudo fsck.vfat -n -v /piusb/usb_share.img | tail -n 50
UDC="$(ls /sys/class/udc | head -n 1)"
echo "$UDC" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC >/dev/null
```

Repair (will modify image):
```bash
echo "" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC >/dev/null
sleep 2
sudo fsck.vfat -a -v /piusb/usb_share.img
UDC="$(ls /sys/class/udc | head -n 1)"
echo "$UDC" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC >/dev/null
```

---

## No UDC (gadget mode not available)
Symptom:
- `/sys/class/udc` is empty

Checks:
```bash
ls /sys/class/udc
tr -d '\0' </proc/device-tree/model; echo
grep -nE '^\[|dwc2|dr_mode' /boot/firmware/config.txt
cat -A /boot/firmware/cmdline.txt
```

Fixes (Pi Zero):
- Ensure `dtoverlay=dwc2,dr_mode=peripheral` is under `[all]` (not under `[cm4]`).
- Remove `modules-load=dwc2` from cmdline if your kernel treats it as unknown.
- Load dwc2 via `/etc/modules-load.d/dwc2.conf`.
- Reboot.

---

## Gadget attached but printer doesn’t enumerate
Check gadget binding:
```bash
cat /sys/kernel/config/usb_gadget/piusb/UDC
cat /sys/kernel/config/usb_gadget/piusb/functions/mass_storage.0/lun.0/file
```

Watch USB events while detaching/attaching:
```bash
sudo dmesg -w
```

Then in another shell:
```bash
echo "" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC
sleep 2
UDC="$(ls /sys/class/udc | head -n 1)"
echo "$UDC" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC
```
You should see `new device is full-speed` / `new address` messages if the printer is connected.
```

---

### `docs/verification.md`
```md
# Verification checklist

## 1) Services are running
```bash
systemctl status usb-gadget.service --no-pager
systemctl status anycubic-watch.service --no-pager
```

## 2) Gadget is attached and points to the correct image
```bash
cat /sys/kernel/config/usb_gadget/piusb/UDC
cat /sys/kernel/config/usb_gadget/piusb/functions/mass_storage.0/lun.0/file
```

Expected:
- UDC prints something like `20980000.usb`
- lun file prints `/piusb/usb_share.img`

## 3) Upload path is correct (staging share)
```bash
testparm -s | sed -n '/^\[anycubic\]/,/^\[/{p}'
ls -lah /srv/anycubic_upload
```

## 4) Watcher sees uploads and triggers sync
Tail logs:
```bash
journalctl -u anycubic-watch.service -f
```

You should see lines like:
- `[anycubic-sync] Processing ...`
- `[anycubic-sync] Copying ...`
- `[anycubic-sync] Done`

## 5) Confirm file is inside the USB image (ground truth)
This temporarily detaches the gadget to avoid concurrent access:

```bash
echo "" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC >/dev/null
sleep 2

sudo umount /mnt/usb_share 2>/dev/null || true
sudo mount -o loop,uid=1000,gid=1000,umask=002 /piusb/usb_share.img /mnt/usb_share
ls -lah /mnt/usb_share
sync
sudo umount /mnt/usb_share

UDC="$(ls /sys/class/udc | head -n 1)"
echo "$UDC" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC >/dev/null
sleep 2
```

## 6) FAT filesystem is clean (printer compatibility)
Read-only check:
```bash
echo "" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC >/dev/null
sleep 2
sudo fsck.vfat -n -v /piusb/usb_share.img | tail -n 50
UDC="$(ls /sys/class/udc | head -n 1)"
echo "$UDC" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC >/dev/null
```

You want no “Dirty bit is set” and no repairs reported.