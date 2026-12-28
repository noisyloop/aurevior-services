# aurevior-services
remove all junk from junk devices so you don't have 80 machines listening to you talk and showing you ads

Bleach for devices you own. No undo, no quarantine, no nagging.

```
sudo ./aurevior bleach              # keep the OS, delete the junk, kill mic and camera
sudo ./aurevior nuke [--no-desktop] # erase every internal disk, then install Debian
sudo ./aurevior verify              # check mic and camera for a pulse
```

It shows you the device, you type its name, it goes. It refuses to run over SSH, from a pipe or from cron.

## Status
Linux only so far. `bleach` is VM-tested. `nuke` is still being tested: do not use it yet. Windows, Android, macOS, Chromebook and iPhone are not built yet.

## Bleach (Linux)
- Purges what's in `lists/linux-junk.txt` (edit it), and stops apt from reinstalling it. Skips a package if removing it would take your desktop, network or kernel along.
- Deletes the camera and mic kernel modules, and blocks them by name in `/etc/modprobe.d/aurevior.conf`.
- Hooks apt, `kernel-install` (Fedora) and pacman to delete them again after every kernel update.
- After the next reboot it tries both and prints the verdict on screen.

**The speakers die too.** Linux uses the same driver for speaker and microphone.

A few shared sound libraries stay, because GPU drivers won't load without them. They can't drive a mic.

What it can't do:
- Delete drivers compiled into the kernel, or modules on read-only systems (Silverblue, SteamOS). It tells you which.
- Stop the mic in a Bluetooth headset: that audio goes through Bluetooth, not these drivers.
- Hook other package managers. Rerun `bleach` after kernel updates there.

## Nuke (PCs)
Boot a Debian live USB and run it from there. It won't erase the disk it's running from.

- Hits every internal disk. USB drives are left alone.
- Uses the drive's own erase: NVMe format with secure erase, ATA security erase, or eMMC secure discard. It then checks that the data changed.
- If a drive has no secure erase, or lies about it, every sector gets overwritten. On an SSD that can miss spare blocks.
- Then installs Debian without camera or mic drivers, and prints a login with a one-time password.

## Tests
`tests/killav_test.sh` runs anywhere, on a fake module tree. The real tests boot throwaway VMs with fake disks:

```
python3 tests/vm/mirror.py WORK/cache &
tests/vm/prepare.sh WORK                      # needs root and WORK/noble-server-cloudimg-amd64.img
tests/vm/bleach.exp WORK/base.raw
tests/vm/nuke.exp WORK/base.raw WORK
```
