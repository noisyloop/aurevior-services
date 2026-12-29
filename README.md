# aurevior-services
remove all junk from junk devices so you don't have 80 machines listening to you talk and showing you ads

Bleach for devices you own. No undo, no quarantine, no nagging.

```
sudo ./aurevior bleach              # keep the OS, delete the junk, kill mic and camera
sudo ./aurevior nuke [--no-desktop] # UNTESTED, don't run: erase every internal disk, install Debian
sudo ./aurevior verify              # check mic and camera for a pulse
```

**Android**, on a USB cable from a Linux or Mac computer with [adb](https://developer.android.com/tools/releases/platform-tools):

```
./aurevior android bleach [--keep-mic] # delete the junk, switch off mic and camera
./aurevior android nuke                # get it ready to sell: sign out, then erase
```

**iPhone or iPad.** Reads and guides only. Works without a cable; with one and [libimobiledevice](https://libimobiledevice.org) it also checks your model and Find My:

```
./aurevior iphone nuke                 # every current way to erase it before selling
./aurevior iphone bleach               # turn off mic, camera, ads and tracking
```

It shows you the device, you type its name, it goes. It refuses to run over SSH, from a pipe or from cron.

## Selling or giving away an old computer?
You may not need this tool.
- **Windows:** Settings > System > Recovery > Reset this PC > Remove everything. Turn on "Clean data" in the options.
- **Mac:** System Settings > General > Transfer or Reset > Erase All Content and Settings (Apple silicon or T2 chip).
- **Keeping it, just want it cleaner:** [BleachBit](https://www.bleachbit.org) clears caches, history and leftovers on Windows and Linux. It doesn't erase a whole computer for sale.

## Where it stands
Linux, Android and iPhone have code. Most other devices have a guide.

| Status | Meaning |
|---|---|
| **Works** | Tested in a VM. Not on real hardware yet. |
| **New** | Tested against a fake device only. Try it on one you can spare. |
| **Untested** | Code exists. Don't run it. |

## Every device
### Ones a script can help with
| Device | Bleach (keep it) | Nuke (get rid of it) |
|---|---|---|
| Linux PC (Ubuntu, Debian) | **Works** | **Untested**, don't run |
| Linux PC (Fedora, Arch) | **Untested** | **Untested**, don't run |
| Android phone or tablet | **New** | **New**: checks it, then you erase it |
| Android TV, Google TV | **New**, USB debugging port needed | **New**: checks it, then you erase it |
| iPhone, iPad | **New**: guide | **New**: checks it, then you erase it |

### Ones with a guide
Each is a full page with three parts: **stop it watching and tracking**, **free it** (root it, replace the firmware, cut the cloud, where that exists), and **wipe it before you sell it**. Read them here, or run `./aurevior guide` for the list and `./aurevior guide <name>` for one. Nothing is installed and nothing on your device is changed; it is instructions.

Two rules run through all of them:
- **To stop the spying, the surest fix is to own the software.** Rooting your own LG TV, flashing [Thingino](https://thingino.com) on your own camera, running [Valetudo](https://valetudo.cloud) on your own vacuum or [ESPHome](https://esphome.io) on your own plug makes it physically unable to phone home. Where that is not possible, block it at the network ([Pi-hole](https://pi-hole.net)).
- **To sell it, remove it from your account first, then factory reset.** A reset alone can leave it locked to you, or leave your data recoverable.

**Computers**
- [Windows PC](guides/windows.txt)
- [Mac](guides/mac.txt)
- [Chromebook](guides/chromebook.txt)
- [Raspberry Pi, Steam Deck and other small computers](guides/small-computer.txt)

**TVs and streaming**
- [Samsung TV](guides/samsung-tv.txt)
- [LG TV](guides/lg-tv.txt)
- [Roku player or TV](guides/roku.txt)
- [Fire TV stick, box or television](guides/fire-tv.txt)
- [Android TV or Google TV](guides/android-tv.txt)
- [Apple TV](guides/apple-tv.txt)

**Things that listen or watch**
- [Amazon Echo and Echo Show](guides/echo.txt)
- [Google Nest or Home speaker, display or camera](guides/google-nest.txt)
- [HomePod](guides/homepod.txt)
- [Sonos speaker](guides/sonos.txt)
- [Doorbell, security camera or baby monitor](guides/camera.txt)
- [Smart toy](guides/smart-toy.txt)
- [Robot vacuum](guides/vacuum.txt)

**Games and gadgets**
- [Xbox](guides/xbox.txt)
- [PlayStation 4 or 5](guides/playstation.txt)
- [Nintendo Switch](guides/switch.txt)
- [Meta Quest headset](guides/vr-headset.txt)
- [Smartwatch or fitness band](guides/watch.txt)
- [Amazon Fire tablet or Kindle](guides/fire-tablet.txt)

**Block what you cannot uninstall**
- [Whole-home tracker blocking (Pi-hole / AdGuard)](guides/network.txt)

**Home and car**
- [Router](guides/router.txt)
- [Printer](guides/printer.txt)
- [Fridge, washer, thermostat, bulb or plug](guides/appliance.txt)
- [Car](guides/car.txt)

Menus move between models and updates, so a path may not match yours exactly. Most steps come from general knowledge, not from testing each device. Where a maker's own page was found, the guide links to it.

Missing one, or a step is wrong? Open an issue with the make and model.

## More detail
The Windows, macOS and Chromebook parts below are plans for scripts. Until then, use the guides.

### Windows
- Remove junk apps for every user, and from the install image so new accounts don't get them.
- Turn off telemetry, ads and Copilot. Home and Pro can't switch diagnostic data fully off by policy: Microsoft only allows that on Enterprise, Education and Server.
- Remove the camera and mic devices, and block their drivers from coming back.
- Catch: Windows files the mic under the same device class as the speakers. Block the whole class and sound goes too.

### Android and Android TV
**Bleach** removes preinstalled junk on the list in `lists/android-junk.txt`. Apps you installed yourself are left alone.
- The factory copies stay in the system partition, so a factory reset brings the junk back. Deleting those too, with root, isn't built.
- On Android 12 and up it asks Android to switch off the mic and camera. That's a switch, not a deletion: anyone holding the phone can turn it back on. **Calls are silent while the mic is off**, so use `--keep-mic` on a phone you call from.

**Nuke** gets a device ready to sell. It checks you're signed out, because a phone reset while signed in can stay locked to you. It checks the storage is encrypted, because that's what makes a reset unrecoverable. Then it shows you the last taps to erase it on the phone itself.
- It doesn't flash LineageOS for you: the steps differ for every model. It points you to the right page.

### macOS
- Delete what the system allows. Turn off Siri, ads and analytics.
- Apple signs the system volume, so its built-in apps and the camera and mic drivers can't simply be deleted. If you want more gone, that's nuke.

### Chromebook
- Order matters: Powerwash, developer mode, firmware write protection off, Full ROM, then Linux.
- Turning write protection off can mean opening the case or using a special cable.
- Full ROM is for Intel and AMD models only. ARM Chromebooks stop at Powerwash.

### iPhone and iPad
Current ways to erase one:

| Situation | Method |
|---|---|
| You have it and know the passcode | Settings > General > Transfer or Reset > Erase All Content and Settings. [The best one](https://support.apple.com/109511): destroys the encryption keys and turns off Activation Lock |
| Forgot the passcode, iOS 15.2 or later | [Reset from the lock screen](https://support.apple.com/118430) |
| Forgot it, older iOS | Recovery mode, then Restore from a computer. Still asks for your Apple Account if Find My was on |
| You don't have it any more | [icloud.com/find](https://icloud.com/find) |

- aurevior never erases an iPhone itself. Apple's own erase is better than anything a script could add.
- iPhone X and older: it also shows the jailbreak and Linux options. postmarketOS boots on the iPhone 7, 8 and X, but it's an experiment, not a daily phone.

## Rules for every device
- Only devices you own, in front of you.
- One question: it shows the name, model and disk, and you type the name.
- Never silent, never over a network.
- After a reboot it tries the mic and camera. If either works, it prints `STILL ALIVE` and what survived.
- If something can't be deleted, it says so in one line.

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
**Not tested yet. Don't run it.**

Boot a Debian live USB and run it from there. It won't erase the disk it's running from.

- Hits every internal disk. USB drives are left alone.
- Uses the drive's own erase: NVMe format with secure erase, ATA security erase, or eMMC secure discard. It then checks that the data changed.
- If a drive has no secure erase, or lies about it, every sector gets overwritten. On an SSD that can miss spare blocks.
- Then installs Debian without camera or mic drivers, and prints a login with a one-time password.

## Tests
`tests/killav_test.sh`, `tests/android_test.sh` and `tests/iphone_test.sh` run anywhere in seconds, on fakes. The real tests boot throwaway VMs with fake disks:

```
python3 tests/vm/mirror.py WORK/cache &
tests/vm/prepare.sh WORK                      # needs root and WORK/noble-server-cloudimg-amd64.img
tests/vm/bleach.exp WORK/base.raw
tests/vm/nuke.exp WORK/base.raw WORK
```
