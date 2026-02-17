# smart-anycubic-photon (Pi Zero WiFi USB for Anycubic)

Expose a Raspberry Pi Zero (W) as a **USB mass-storage device** to an Anycubic Photon printer,
while uploading `.pwmx` files over Wi‑Fi via **SMB**.

## Design (v2-safe)
- SMB share is **staging only**: `/srv/anycubic_upload`
- Printer sees a FAT32 image: `/piusb/usb_share.img` (2GB, label `PHOTONUSB`)
- When a new file arrives, we run a transaction:
  1) detach gadget (logical unplug)
  2) mount image locally
  3) copy file(s) into image
  4) sync + unmount
  5) reattach gadget (printer remounts and sees new files)

This prevents FAT corruption from concurrent access.

## Supported hardware
- Raspberry Pi Zero W Rev 1.1 (tested)
- Raspberry Pi Zero / Zero 2 W should work similarly

## Quick start
1) Copy config:
```bash
cp install/config.example.env install/config.env
nano install/config.env