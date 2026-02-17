# Architecture

## Entities
- USB image: `/piusb/usb_share.img` (FAT32, label PHOTONUSB)
- Staging dir: `/srv/anycubic_upload` (SMB share `anycubic`)
- Gadget: configfs `/sys/kernel/config/usb_gadget/piusb`

## Data flow
Mac -> SMB -> staging dir -> (transaction) -> FAT image -> USB gadget -> printer

## Transaction (exclusive ownership)
1) Detach gadget (UDC="")
2) Mount image loopback
3) Copy `.pwmx` into image
4) sync + unmount
5) Attach gadget (UDC=20980000.usb)