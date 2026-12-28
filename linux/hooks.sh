# Installs the executioner and everything that calls it again after kernel updates.
# DEST is empty on a live system, or the mount point of a fresh install.
install_hooks() {
  local dest=${1:-} src=$2 any=0
  install -Dm755 "$src/linux/killav.sh" "$dest/usr/local/sbin/aurevior-killav"
  if [[ -x $dest/usr/bin/dpkg ]]; then
    any=1
    # Kernel handbook ch. 8: arg 1 is the version. "00-" sorts before
    # initramfs-tools, so the new initramfs is built without the drivers.
    install -d "$dest/etc/kernel/postinst.d" "$dest/etc/apt/apt.conf.d"
    cat > "$dest/etc/kernel/postinst.d/00-aurevior" <<'S'
#!/bin/sh
[ -n "$1" ] && /usr/local/sbin/aurevior-killav --quiet --no-initramfs "$1"
exit 0
S
    chmod 755 "$dest/etc/kernel/postinst.d/00-aurevior"
    # Catches modules that ship separately (linux-modules-extra, DKMS).
    echo 'DPkg::Post-Invoke { "/usr/local/sbin/aurevior-killav --quiet || true"; };' > "$dest/etc/apt/apt.conf.d/99aurevior"
  fi
  if [[ -x $dest/usr/bin/kernel-install && ! -x $dest/usr/bin/dpkg && ! -x $dest/usr/bin/pacman ]]; then
    any=1; install -d "$dest/etc/kernel/install.d"
    cat > "$dest/etc/kernel/install.d/10-aurevior.install" <<'S'
#!/bin/sh
[ "$1" = add ] && /usr/local/sbin/aurevior-killav --quiet --no-initramfs "$2"
exit 0
S
    chmod 755 "$dest/etc/kernel/install.d/10-aurevior.install"
  fi
  if [[ -x $dest/usr/bin/pacman ]]; then
    any=1; install -d "$dest/etc/pacman.d/hooks"
    # After depmod (60) and dkms (70), before mkinitcpio (90).
    cat > "$dest/etc/pacman.d/hooks/80-aurevior.hook" <<'S'
[Trigger]
Operation = Install
Operation = Upgrade
Type = Path
Target = usr/lib/modules/*

[Action]
Description = Evicting camera and mic drivers...
When = PostTransaction
Exec = /usr/local/sbin/aurevior-killav --quiet --no-initramfs
S
  fi
  ((any)) || cant "hook this package manager. Rerun bleach after kernel updates."
}

# One check after the next reboot, on screen, then it removes itself.
install_verify() {
  local dest=${1:-} src=$2
  install -Dm755 "$src/linux/verify.sh" "$dest/usr/local/sbin/aurevior-verify"
  install -d "$dest/var/lib/aurevior" "$dest/etc/systemd/system/multi-user.target.wants" "$dest/etc/profile.d"
  rm -f "$dest/var/lib/aurevior/verdict"
  : > "$dest/var/lib/aurevior/pending"
  cat > "$dest/etc/systemd/system/aurevior-verify.service" <<'S'
[Unit]
Description=aurevior: are the mic and camera dead?
ConditionPathExists=/var/lib/aurevior/pending
After=systemd-udev-trigger.service systemd-modules-load.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/aurevior-verify --boot
StandardOutput=journal+console

[Install]
WantedBy=multi-user.target
S
  ln -sf ../aurevior-verify.service "$dest/etc/systemd/system/multi-user.target.wants/aurevior-verify.service"
  # Shows the verdict once per user, in the first terminal they open.
  cat > "$dest/etc/profile.d/aurevior.sh" <<'S'
if [ -t 1 ] && [ -f /var/lib/aurevior/verdict ] && [ ! "$HOME/.aurevior-seen" -nt /var/lib/aurevior/verdict ]; then
  cat /var/lib/aurevior/verdict; touch "$HOME/.aurevior-seen"
fi
S
}
