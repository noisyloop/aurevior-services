#!/usr/bin/env bash
# Builds a throwaway VM image from the Ubuntu cloud image. Usage: prepare.sh WORKDIR
# Needs root, qemu-utils, fdisk, mirror.py running, and WORKDIR/noble-server-cloudimg-amd64.img
set -euo pipefail
W=$(readlink -f "$1"); R=$(cd "$(dirname "$0")/../.." && pwd); M=$W/mnt; I=$W/base.raw OLD=6.8.0-31-generic
loops=()
cleanup() { umount -R "$M" 2>/dev/null || true; for l in "${loops[@]}"; do losetup -d "$l" || true; done; }
trap cleanup EXIT
qemu-img convert -O raw "$W/noble-server-cloudimg-amd64.img" "$I"; truncate -s 6G "$I"
sfdisk -q --relocate gpt-bak-std "$I"; echo ", +" | sfdisk -q -N1 "$I"
part() { sfdisk -d "$I" | sed -n "s/^.*raw$1 : start= *\([0-9]*\), size= *\([0-9]*\),.*/\1 \2/p"; }
attach() { local s n; read -r s n < <(part "$1"); LOOP=$(losetup -f --show -o $((s*512)) --sizelimit $((n*512)) "$I"); loops+=("$LOOP"); }
mkdir -p "$M"
attach 1; e2fsck -fp "$LOOP" >/dev/null || true; resize2fs "$LOOP" >/dev/null 2>&1; mount "$LOOP" "$M"
attach 16; mount "$LOOP" "$M/boot"
for d in dev dev/pts proc sys; do mount --bind /$d "$M/$d"; done

touch "$M/etc/cloud/cloud-init.disabled"
echo box-of-lies > "$M/etc/hostname"
printf '127.0.0.1 localhost box-of-lies mirror.test\n' > "$M/etc/hosts"
rm -f "$M"/etc/apt/sources.list.d/*
for p in noble noble-updates noble-security; do echo "deb http://mirror.test:8099/ubuntu $p main universe"; done > "$M/etc/apt/sources.list"
printf '#!/bin/sh\nexit 101\n' > "$M/usr/sbin/policy-rc.d"; chmod +x "$M/usr/sbin/policy-rc.d"
# Start on the original 24.04 kernel so the VM can do a genuine kernel update.
chroot "$M" /bin/bash -ec "export DEBIAN_FRONTEND=noninteractive; apt-get -qq update
  apt-get -y --no-install-recommends install linux-image-$OLD linux-modules-extra-$OLD popularity-contest apport kerneloops alsa-utils debootstrap nvme-cli
  apt-get -y purge 'linux-image-6.8.0-1*' 'linux-modules-6.8.0-1*' linux-virtual linux-image-virtual snapd
  apt-get -qq update; apt-get -y -d --no-install-recommends install linux-image-generic" > "$W/prepare.log" 2>&1
rm "$M/usr/sbin/policy-rc.d"
# The virtual camera driver, asked for at every boot like real hardware would.
echo vivid > "$M/etc/modules-load.d/fake-camera.conf"
mkdir -p "$M/etc/systemd/system/serial-getty@ttyS0.service.d"
printf '[Service]\nExecStart=\nExecStart=-/sbin/agetty -a root --keep-baud 115200 %%I dumb\n' > "$M/etc/systemd/system/serial-getty@ttyS0.service.d/auto.conf"
printf 'network:\n  version: 2\n  ethernets:\n    all: {match: {name: "e*"}, dhcp4: true}\n' > "$M/etc/netplan/50-vm.yaml"; chmod 600 "$M/etc/netplan/50-vm.yaml"
chroot "$M" systemctl mask -q systemd-networkd-wait-online unattended-upgrades apt-daily.timer apt-daily-upgrade.timer
printf '127.0.0.1 localhost box-of-lies\n10.0.2.2 mirror.test\n' > "$M/etc/hosts"
mkdir -p "$M/root/aurevior"; cp -r "$R"/{aurevior,lib,lists,linux} "$M/root/aurevior/"
# grub-probe can't see through loop offsets, so the first boot menu is handmade.
cat > "$M/boot/grub/grub.cfg" <<G
insmod part_gpt
insmod ext2
search --no-floppy --label BOOT --set=root
linux /vmlinuz-$OLD root=LABEL=cloudimg-rootfs ro console=tty1 console=ttyS0
initrd /initrd.img-$OLD
boot
G
ls "$M/lib/modules"
