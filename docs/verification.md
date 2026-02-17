# Verification checklist

This checklist verifies the full pipeline:

Mac/PC -> SMB staging -> watcher -> transactional sync -> FAT image -> USB gadget -> printer

It does **not** require physical access to the printer UI; it verifies everything on the Pi side that must be true for the printer to see the files.

---

## 1) Services are running
```bash
systemctl status usb-gadget.service --no-pager
systemctl status anycubic-watch.service --no-pager
```

Expected:
- both are `active (running)` or `active (exited)` (usb-gadget is oneshot)

---

## 2) Gadget is attached and points to the correct image
```bash
cat /sys/kernel/config/usb_gadget/piusb/UDC
cat /sys/kernel/config/usb_gadget/piusb/functions/mass_storage.0/lun.0/file
```

Expected:
- UDC prints something like `20980000.usb`
- lun file prints `/piusb/usb_share.img`

---

## 3) Samba share points to staging directory
```bash
testparm -s | sed -n '/^\[anycubic\]/,/^\[/{p}'
ls -lah /srv/anycubic_upload
```

Expected:
- `path = /srv/anycubic_upload`
- uploaded files appear in that directory until synced

---

## 4) Watcher triggers sync transactions
Tail logs:
```bash
journalctl -u anycubic-watch.service -f
```

Expected log lines when you upload a file:
- `[anycubic-sync] Processing ...`
- `[anycubic-sync] Copying ...`
- `[anycubic-sync] Done`

---

## 5) Confirm file is inside the USB image (ground truth)
This temporarily detaches the gadget to avoid concurrent access.

```bash
# detach gadget (logical unplug)
echo "" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC >/dev/null
sleep 2

# mount image
sudo umount /mnt/usb_share 2>/dev/null || true
sudo mount -o loop,uid=1000,gid=1000,umask=002 /piusb/usb_share.img /mnt/usb_share

# list contents (this is what the printer will see)
ls -lah /mnt/usb_share

# unmount + reattach
sync
sudo umount /mnt/usb_share
UDC="$(ls /sys/class/udc | head -n 1)"
echo "$UDC" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC >/dev/null
sleep 2
```

Expected:
- your `.pwmx` files are listed under `/mnt/usb_share`

---

## 6) FAT filesystem is clean (printer compatibility)
Some embedded hosts refuse to mount a “dirty” FAT volume. This is a read-only check.

```bash
echo "" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC >/dev/null
sleep 2
sudo fsck.vfat -n -v /piusb/usb_share.img | tail -n 50
UDC="$(ls /sys/class/udc | head -n 1)"
echo "$UDC" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC >/dev/null
```

Expected:
- no “Dirty bit is set”
- no repairs reported

---

## 7) Confirm the printer is enumerating the gadget (USB link check)
This is the closest “remote” proof that the printer sees the USB device electrically.

In one SSH session:
```bash
sudo dmesg -w
```

In another SSH session, force a re-enumeration:
```bash
echo "" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC
sleep 2
UDC="$(ls /sys/class/udc | head -n 1)"
echo "$UDC" | sudo tee /sys/kernel/config/usb_gadget/piusb/UDC
```

Expected in `dmesg` (when printer is connected):
- `dwc2 ... bound driver configfs-gadget.piusb`
- `dwc2 ... new device is full-speed`
- `dwc2 ... new address 1`

If you see nothing, the printer DATA cable is not connected or the host is off.