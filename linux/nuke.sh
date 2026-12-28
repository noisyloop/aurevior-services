# Sourced by ./aurevior. Erases every internal disk, then installs Debian.
SUITE=trixie MIRROR=${AUREVIOR_MIRROR:-http://deb.debian.org/debian}
MIN_GB=8 MIN_MB=480

disk_of() { lsblk -nso NAME,TYPE -r "$1" 2>/dev/null | awk '$2=="disk"{print $1}'; }

# Disks the running system lives on (root, or the live medium).
boot_disks() {
  local m s
  for m in / /run/live/medium /cdrom /run/initramfs/live /run/archiso/bootmnt; do
    s=$(findmnt -nvo SOURCE "$m" 2>/dev/null) && [[ $s == /dev/* ]] && disk_of "$s"
  done | sort -u
}
internal_disks() {
  lsblk -dnrbo NAME,TYPE,RM,TRAN,SIZE | sed 's/  / - /' |
    awk '$2=="disk" && $3==0 && $4!="usb" && $5>0 && $1 !~ /^(loop|ram|zram|md|dm-|nbd|fd)|boot[01]$|rpmb$/ {print $1}'
}

release_disk() {   # unmount and let go of everything stacked on the disk
  local d=$1 n t
  lsblk -nrpo NAME,TYPE "/dev/$d" | tac | while read -r n t; do
    swapoff "$n" 2>/dev/null; umount -A "$n" 2>/dev/null
    case $t in crypt) cryptsetup close "$n" ;; lvm) dmsetup remove "$n" ;; raid*) mdadm --stop "$n" ;; esac >/dev/null 2>&1
  done
  ! lsblk -nro MOUNTPOINT "/dev/$d" | grep -q .
}

samples() {   # hashes of 16 spots across the disk, bypassing the page cache
  local d=$1 size i off
  size=$(($(blockdev --getsize64 "/dev/$d") / 1048576))
  for i in {0..15}; do
    off=$((size * i / 16))
    echo "$off $(dd if="/dev/$d" bs=1M count=1 skip=$off iflag=direct status=none 2>/dev/null | sha256sum | cut -c1-64)"
  done
}
ZERO=$(head -c 1048576 /dev/zero | sha256sum | cut -c1-64)
erased() {    # $1 disk, $2 samples from before: every non-zero spot must have changed
  local now; now=$(samples "$1")
  ! grep -Fxf <(grep -v "$ZERO" <<<"$2") <<<"$now" >/dev/null
}

erase_nvme() {   # nvme-format(1): --ses=2 crypto erase, --ses=1 user data erase
  local d=$1 fna; fna=$(nvme id-ctrl "/dev/$d" -o json 2>/dev/null | sed -n 's/.*"fna"[^0-9]*\([0-9]*\).*/\1/p')
  if ((${fna:-0} & 4)); then nvme format "/dev/$d" --ses=2 --force >/dev/null 2>&1 && { HOW="NVMe crypto erase"; return 0; }; fi
  nvme format "/dev/$d" --ses=1 --force >/dev/null 2>&1 && HOW="NVMe secure format"
}
erase_ata() {    # kernel wiki, ATA Secure Erase
  local d=$1 info cmd=--security-erase
  info=$(hdparm -I "/dev/$d" 2>/dev/null) || return 1
  grep -Eq '^[[:space:]]+supported$' <<<"${info#*Security:}" || return 1
  if grep -Eq '^[[:space:]]+frozen' <<<"$info"; then
    echo "   $d is frozen by the BIOS. Napping 5 seconds to thaw it..."
    rtcwake -m mem -s 5 >/dev/null 2>&1; sleep 3
    info=$(hdparm -I "/dev/$d" 2>/dev/null)
    grep -Eq '^[[:space:]]+frozen' <<<"$info" && return 1
  fi
  grep -q 'supported: enhanced erase' <<<"$info" && cmd=--security-erase-enhanced
  hdparm --user-master u --security-set-pass aurevior "/dev/$d" >/dev/null 2>&1 || return 1
  if hdparm --user-master u $cmd aurevior "/dev/$d" >/dev/null 2>&1; then HOW="ATA ${cmd#--}"; return 0; fi
  # Never leave a drive locked behind us.
  hdparm --user-master u --security-disable aurevior "/dev/$d" >/dev/null 2>&1
  return 1
}
erase_disk() {
  local d=$1 before; HOW=
  before=$(samples "$d")
  case $d in
    nvme*)   erase_nvme "$d" ;;
    mmcblk*) blkdiscard -f -s "/dev/$d" >/dev/null 2>&1 && HOW="eMMC secure discard" ;;
    sd*)     erase_ata "$d" ;;
  esac
  blockdev --flushbufs "/dev/$d"
  if [[ -n $HOW ]] && erased "$d" "$before"; then zap "/dev/$d ($HOW)"; return 0; fi
  if [[ -n $HOW ]]; then cant "trust /dev/$d: it claimed $HOW and kept the data"
  else cant "secure-erase /dev/$d, the drive doesn't offer it (or is frozen)"; fi
  echo "   Overwriting every sector instead. This is the slow way."
  blkdiscard -f -z "/dev/$d" 2>/dev/null || dd if=/dev/zero of="/dev/$d" bs=4M oflag=direct status=progress 2>&1 | tail -1
  blockdev --flushbufs "/dev/$d"
  if erased "$d" "$before"; then zap "/dev/$d (overwritten; spare blocks inside an SSD may keep scraps)"
  else printf '%s\n' "${R}STILL ALIVE${N}: /dev/$d kept its data. Use a drill."; return 1; fi
}

linux_blockers() {   # prints why Linux can't be installed, or nothing
  local d gb best=0
  case $(uname -m) in x86_64|aarch64) ;; *) echo "no installer for $(uname -m)"; return ;; esac
  (($(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo) >= MIN_MB)) || { echo "not enough memory"; return; }
  for d in "$@"; do gb=$(($(blockdev --getsize64 "/dev/$d") / 1000000000)); ((gb > best)) && best=$gb; done
  ((best >= MIN_GB)) || { echo "no disk of $MIN_GB GB or more"; return; }
  [[ $(uname -m) == x86_64 || -d /sys/firmware/efi ]] || { echo "this ARM board has no UEFI"; return; }
  curl -fsI -m 20 "$MIRROR/dists/$SUITE/Release" >/dev/null 2>&1 || { echo "can't reach $MIRROR"; return; }
  need debootstrap debootstrap && need sfdisk fdisk && need mkfs.vfat dosfstools && need mkfs.ext4 e2fsprogs && need_keyring || echo "installer tools are missing"
}
need() {   # command, package: fetch it into the live system if absent
  command -v "$1" >/dev/null && return 0
  if [[ -z ${APT_FRESH:-} ]]; then apt-get -qq update >/dev/null 2>&1; APT_FRESH=1; fi
  apt-get -y install "$2" >/dev/null 2>&1; command -v "$1" >/dev/null
}

KEYRING=/usr/share/keyrings/debian-archive-keyring.gpg
need_keyring() { [[ -s $KEYRING ]] || apt-get -y install debian-archive-keyring >/dev/null 2>&1; [[ -s $KEYRING ]]; }

install_linux() {
  local d=$1 p= arch efi=0 grub pkgs pass user=me m=/mnt/aurevior
  [[ $d =~ [0-9]$ ]] && p=p
  arch=$(dpkg --print-architecture 2>/dev/null || { [[ $(uname -m) == aarch64 ]] && echo arm64 || echo amd64; })
  [[ -d /sys/firmware/efi ]] && efi=1
  ((efi)) && grub="grub-efi-$arch-signed shim-signed grub-efi-$arch" || grub=grub-pc
  # BIOS boot partition + ESP, so the disk boots on either kind of firmware.
  sfdisk -q --wipe always "/dev/$d" <<< $'label: gpt\nsize=2MiB, type=21686148-6449-6E6F-744E-656564454649\nsize=512MiB, type=U\ntype=L\n' || return 1
  udevadm settle
  mkfs.vfat -F32 "/dev/$d${p}2" >/dev/null && mkfs.ext4 -qF "/dev/$d${p}3" || return 1
  mkdir -p $m && mount "/dev/$d${p}3" $m && mkdir -p $m/boot/efi && mount "/dev/$d${p}2" $m/boot/efi || return 1
  echo "   Downloading Debian $SUITE. Go make a coffee."
  debootstrap --force-check-gpg --keyring="$KEYRING" --arch="$arch" "$SUITE" $m "$MIRROR" > /tmp/aurevior-install.log 2>&1 || return 1
  local u3 u2; u3=$(blkid -s UUID -o value "/dev/$d${p}3"); u2=$(blkid -s UUID -o value "/dev/$d${p}2")
  printf 'UUID=%s / ext4 errors=remount-ro 0 1\nUUID=%s /boot/efi vfat umask=0077 0 1\n' "$u3" "$u2" > $m/etc/fstab
  echo aurevior > $m/etc/hostname; printf '127.0.0.1 localhost\n127.0.1.1 aurevior\n' > $m/etc/hosts
  printf 'deb %s %s main non-free-firmware\ndeb %s %s-updates main non-free-firmware\ndeb %s/debian-security %s-security main non-free-firmware\n' \
    "$MIRROR" $SUITE "$MIRROR" $SUITE "${MIRROR%/debian}" $SUITE > $m/etc/apt/sources.list
  cp /etc/resolv.conf $m/etc/resolv.conf 2>/dev/null
  # Hooks go in before the kernel, so camera and mic drivers never get a first day.
  install_hooks $m "$HERE"; install_verify $m "$HERE"
  local x; for x in dev dev/pts proc sys run; do mount --bind /$x $m/$x; done
  pkgs="linux-image-$arch $grub initramfs-tools network-manager sudo kmod firmware-linux firmware-iwlwifi firmware-realtek firmware-atheros"
  ((DESKTOP)) && pkgs+=" task-xfce-desktop"
  pass=$(LC_ALL=C tr -dc 'a-hjkmnp-z2-9' < /dev/urandom | head -c 12)
  cat > $m/root/setup.sh <<S
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get -y -o APT::Install-Recommends=$DESKTOP install $pkgs
useradd -m -s /bin/bash -G sudo $user
echo '$user:$pass' | chpasswd
passwd -e $user
/usr/local/sbin/aurevior-killav
$( ((efi)) && echo "grub-install --target=$([[ $arch == arm64 ]] && echo arm64 || echo x86_64)-efi --efi-directory=/boot/efi --force-extra-removable" || echo "grub-install --target=i386-pc /dev/$d")
${AUREVIOR_CMDLINE:+sed -i 's|^GRUB_CMDLINE_LINUX=.*|GRUB_CMDLINE_LINUX=\"$AUREVIOR_CMDLINE\"|' /etc/default/grub}
update-grub
S
  chroot $m /bin/bash /root/setup.sh >> /tmp/aurevior-install.log 2>&1; local rc=$?
  rm -f $m/root/setup.sh; umount -R $m
  ((rc == 0)) || return 1
  zap "Debian $SUITE is on /dev/$d. Pull the USB stick and reboot."
  echo "   login:    ${B}$user${N}"
  echo "   password: ${B}$pass${N}  (it makes you pick your own at first login)"
}

nuke() {
  local d b name all=() dead=() target= blockers failed=0
  mapfile -t all < <(internal_disks)
  ((${#all[@]})) || die "I see no internal disks."
  for b in $(boot_disks); do for d in "${all[@]}"; do
    [[ $b != "$d" ]] || die "I'm running from /dev/$d and won't saw off my own branch. Boot a Debian live USB and run me there."
  done; done
  for d in "${all[@]}"; do
    [[ $d == nvme* ]] && { need nvme nvme-cli || cant "find nvme-cli, so NVMe drives get overwritten instead"; }
    [[ $d == sd* ]] && { need hdparm hdparm || cant "find hdparm, so SATA drives get overwritten instead"; }
  done
  blockers=$(linux_blockers "${all[@]}")
  name=$(cat /sys/class/dmi/id/product_name 2>/dev/null | xargs); [[ -n $name ]] || name=$(hostname)

  echo; loud "NUKE"
  echo "   name   $name"
  echo "   model  $(model_name)"
  for d in "${all[@]}"; do echo "   disk   $(lsblk -dno PATH,SIZE,MODEL,SERIAL "/dev/$d" | xargs)"; done
  echo "   dies   ${R}everything on every disk above.${N}"
  if [[ -z $blockers ]]; then echo "   then   Debian $SUITE goes on"; else echo "   then   no Linux: $blockers"; fi
  confirm "$name"

  loud "Erasing"
  for d in "${all[@]}"; do
    if ! release_disk "$d"; then cant "let go of /dev/$d, something is using it"; failed=1; continue; fi
    if erase_disk "$d"; then dead+=("$d"); else failed=1; fi
  done
  # Prefer the fastest disk that is big enough: NVMe, then SSD, then the rest.
  target=$(for d in "${dead[@]}"; do
    (($(blockdev --getsize64 "/dev/$d") >= MIN_GB * 1000000000)) || continue
    case $d in nvme*) echo "0 $d" ;; *) echo "$((1 + $(cat "/sys/block/$d/queue/rotational"))) $d" ;; esac
  done | sort | awk 'NR==1{print $2}')
  if [[ -z $blockers && -n $target ]]; then
    loud "Linux"
    install_linux "$target" || { cant "finish the install. Log: /tmp/aurevior-install.log"; umount -R /mnt/aurevior 2>/dev/null; failed=1; }
  fi
  aurevoir
  return $failed
}
