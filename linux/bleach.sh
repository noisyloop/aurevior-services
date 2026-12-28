# Sourced by ./aurevior. Keeps the OS, deletes the junk.
JUNK_FILE=$HERE/lists/linux-junk.txt
# Never let a purge drag any of these out with it.
VITAL='^(linux-image|linux-generic|systemd|sudo|apt|dpkg|network-manager|netplan|gdm3|lightdm|sddm|gnome-shell|plasma-desktop|plasma-workspace|xorg|xserver-xorg|openssh-server|cryptsetup|grub|initramfs-tools|bash|libc6)'

junk_list() { sed 's/#.*//; s/[[:space:]]//g; /^$/d' "$JUNK_FILE"; }

model_name() {
  local v m; v=$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null); m=$(cat /sys/class/dmi/id/product_name 2>/dev/null)
  [[ -n $m ]] || m=$(tr -d '\0' < /proc/device-tree/model 2>/dev/null)
  echo "${v:+$v }${m:-unknown model}"
}

purge_apt() {
  local p sim hostage todo=() out=
  while read -r p; do
    [[ $(dpkg-query -W -f '${db:Status-Status}' "$p" 2>/dev/null) =~ ^(installed|config-files)$ ]] || continue
    if ! sim=$(LC_ALL=C apt-get -s purge "$p" 2>/dev/null); then cant "purge $p, apt refuses"; continue; fi
    hostage=$(awk '/^(Purg|Remv) /{print $2}' <<<"$sim" | grep -E "$VITAL" | head -1)
    [[ -z $hostage ]] || { cant "purge $p, it takes $hostage hostage"; continue; }
    todo+=("$p")
  done < <(junk_list)
  if ((${#todo[@]})); then
    if out=$(DEBIAN_FRONTEND=noninteractive apt-get -y -o DPkg::Lock::Timeout=120 purge "${todo[@]}" 2>&1); then
      for p in "${todo[@]}"; do zap "$p"; done
    else cant "purge everything: $(grep '^E:' <<<"$out" | head -1)"; fi
  fi
  # apt_preferences(5): a negative priority keeps a package from being installed.
  { echo "# aurevior: junk stays gone. Delete a block to allow one back."
    junk_list | while read -r p; do printf 'Package: %s\nPin: release *\nPin-Priority: -1\n\n' "$p"; done
  } > /etc/apt/preferences.d/aurevior
  if [[ -f /etc/default/motd-news ]]; then
    sed -i 's/^ENABLED=.*/ENABLED=0/' /etc/default/motd-news; rm -f /var/cache/motd-news; zap "ads in your login message"
  fi
  # Ubuntu's sales pitch, at login and inside apt. dpkg leaves deleted conffiles deleted.
  local ad found=0
  for ad in /etc/update-motd.d/{10-help-text,50-motd-news,88-esm-announce,90-updates-available,91-contract-ua-esm-status} /etc/apt/apt.conf.d/20apt-esm-hook.conf; do
    [[ -e $ad ]] && rm -f "$ad" && found=1
  done
  ((found)) && zap "Ubuntu Pro's sales pitch"
  if command -v pro >/dev/null; then pro config set apt_news=false >/dev/null 2>&1 && zap "ads in apt"; fi
}

purge_rpm() {
  local p err have=()
  while read -r p; do rpm -q "$p" >/dev/null 2>&1 && have+=("$p"); done < <(junk_list)
  if ((${#have[@]})); then
    # rpm -e refuses to break dependencies, so nothing useful gets dragged out.
    if rpm -e "${have[@]}" 2>/dev/null; then for p in "${have[@]}"; do zap "$p"; done
    else for p in "${have[@]}"; do
      if err=$(rpm -e "$p" 2>&1); then zap "$p"; else cant "remove $p, $(sed -n 2p <<<"$err" | xargs)"; fi
    done; fi
  fi
  # "countme" is how Fedora counts installs.
  if grep -qs '^countme=1' /etc/yum.repos.d/*.repo; then sed -i 's/^countme=1/countme=0/' /etc/yum.repos.d/*.repo; zap "Fedora's head count"; fi
}

purge_pacman() {
  local p err
  while read -r p; do
    pacman -Qq "$p" >/dev/null 2>&1 || continue
    if err=$(pacman -Rn --noconfirm "$p" 2>&1); then zap "$p"; else cant "remove $p, ${err##*:: }"; fi
  done < <(junk_list)
}

bleach() {
  local name; name=$(hostname)
  echo; loud "BLEACH"
  echo "   name   $name"
  echo "   model  $(model_name)"
  echo "   disk   $(lsblk -dno NAME,SIZE,MODEL -e 1,7,11,252 2>/dev/null | xargs -L1 2>/dev/null | paste -sd';' )"
  echo "   dies   telemetry, ads, junk apps, camera and mic drivers. For good."
  echo "   also   ${B}the speakers.${N} Linux uses the same driver for both. No sound after this."
  confirm "$name"

  loud "Junk"
  if command -v apt-get >/dev/null; then purge_apt
  elif [[ -e /run/ostree-booted ]]; then cant "delete packages or drivers, this OS image is read-only. Try nuke."; aurevoir; return 1
  elif command -v rpm >/dev/null; then purge_rpm
  elif command -v pacman >/dev/null; then purge_pacman
  else cant "speak this package manager"; fi

  loud "Camera and mic"
  install_hooks "" "$HERE"
  /usr/local/sbin/aurevior-killav || BAD=1
  if [[ -d /run/systemd/system ]]; then install_verify "" "$HERE"
  else cant "check after reboot without systemd. Run: aurevior verify"; fi
  cant "stop a Bluetooth headset or a phone from having its own mic"

  echo; loud "Reboot. Drivers already in memory die then, and I'll check for a pulse."
  aurevoir
  return "${BAD:-0}"
}
