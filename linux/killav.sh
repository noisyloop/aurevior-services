#!/usr/bin/env bash
# Deletes camera + mic kernel modules. Installed as /usr/local/sbin/aurevior-killav
# and re-run by the package hooks after every kernel update.
#   killav.sh [--root DIR] [--no-initramfs] [--quiet] [--dry-run] [KERNEL_VERSION...]
set -uo pipefail
ROOT="" INITRAMFS=1 QUIET=0 DRY=0 VERSIONS=()
while (($#)); do case $1 in
  --root) ROOT=${2%/}; shift ;;
  --no-initramfs) INITRAMFS=0 ;;
  --quiet) QUIET=1 ;;
  --dry-run) DRY=1 ;;
  -*) echo "killav: unknown option $1" >&2; exit 2 ;;
  *) VERSIONS+=("$1") ;;
esac; shift; done
say() { ((QUIET)) || printf '%s\n' "$*"; }
MODDIR=$ROOT/lib/modules
BLOCK=$ROOT/etc/modprobe.d/aurevior.conf

# stdin: module paths relative to /lib/modules/VERSION. $1: modules.dep
# Prints "KILL path" or "SPARE path". SPARE = shared plumbing that a driver
# we are not deleting (GPU, laptop hotkeys...) cannot load without.
classify() {
  awk -v depfile="$1" '
    function base(p) { sub(/.*\//,"",p); sub(/\.ko.*/,"",p); gsub(/-/,"_",p); return p }
    function intree(p) {
      # cec and rc are HDMI/remote-control plumbing that GPU drivers link against
      if (p ~ /(^|\/)drivers\/media\/(cec|rc)\//) return 0
      return p ~ /(^|\/)(sound|drivers\/media|drivers\/staging\/media)\//
    }
    BEGIN {
      while ((getline line < depfile) > 0) {
        i = index(line, ":"); deps[substr(line,1,i-1)] = substr(line,i+1)
      }
    }
    { files[++n] = $0 }
    END {
      for (i=1;i<=n;i++) {
        p = files[i]; t = intree(p)
        # DKMS / out-of-tree drivers: judged by what they plug into
        if (!t && p !~ /^kernel\//) {
          m = split(deps[p], d, " ")
          for (j=1;j<=m;j++) if (base(d[j]) ~ /^(videodev|snd_pcm)$/) t = 1
        }
        target[p] = t
      }
      for (i=1;i<=n;i++) if (!target[files[i]]) {
        m = split(deps[files[i]], d, " ")
        for (j=1;j<=m;j++) if (target[d[j]]) spare[d[j]] = 1
      }
      for (i=1;i<=n;i++) if (target[files[i]])
        print (spare[files[i]] ? "SPARE " : "KILL ") files[i]
    }'
}

modname() { local n=${1##*/}; n=${n%%.ko*}; printf '%s\n' "${n//-/_}"; }

rebuild_initramfs() {
  local v=$1
  if command -v update-initramfs >/dev/null; then update-initramfs -u -k "$v"
  elif command -v dracut >/dev/null; then dracut --force --kver "$v"
  elif command -v mkinitcpio >/dev/null; then mkinitcpio -P
  else return 0; fi >/dev/null 2>&1 || {
    echo "CAN'T: rebuild the initramfs for $v. Old copies may linger in it." >&2; return 1; }
}

kill_kernel() {
  local v=$1 base=$MODDIR/$1 plan verb path kills=() spares=() n rc=0
  [[ -d $base ]] || return 0
  [[ -f $base/modules.dep ]] || depmod ${ROOT:+-b "$ROOT"} "$v" 2>/dev/null
  if [[ ! -s $base/modules.dep ]]; then
    # Headers-only leftovers have no modules at all; anything else is a real problem.
    [[ -n $(find "$base/" -name '*.ko*' -print -quit 2>/dev/null) ]] || return 0
    echo "CAN'T: no module map for $v, so I won't guess what's safe to delete." >&2; return 1
  fi
  plan=$(cd "$base" && find . -type f \( -name '*.ko' -o -name '*.ko.gz' -o -name '*.ko.xz' -o -name '*.ko.zst' \) -printf '%P\n' | classify modules.dep)
  while read -r verb path; do
    case $verb in KILL) kills+=("$path") ;; SPARE) spares+=("$path") ;; esac
  done <<<"$plan"

  if ((${#kills[@]})); then
    if ((DRY)); then say "would delete ${#kills[@]} camera/mic modules from $v"
    else
      # Block list first: if we are interrupted, nothing loads anyway.
      mkdir -p "${BLOCK%/*}"
      { [[ -f $BLOCK ]] && grep '^install ' "$BLOCK"
        for path in "${kills[@]}"; do n=$(modname "$path"); echo "install $n /bin/false"; done
      } | sort -u > "$BLOCK.new"
      { echo "# aurevior: camera and mic drivers. Deleted, and not welcome back."; cat "$BLOCK.new"; } > "$BLOCK.tmp"
      mv "$BLOCK.tmp" "$BLOCK"; rm -f "$BLOCK.new"
      if ! (cd "$base" && printf '%s\0' "${kills[@]}" | xargs -0 rm -f --); then
        echo "CAN'T: delete modules for $v (read-only system?). Blocked from loading instead." >&2; rc=1
      fi
      depmod ${ROOT:+-b "$ROOT"} "$v" || { echo "CAN'T: depmod failed for $v" >&2; rc=1; }
      ((INITRAMFS)) && { rebuild_initramfs "$v" || rc=1; }
      ((rc)) || say "  $v: ${#kills[@]} camera/mic modules deleted. They were bad listeners. Well, good ones."
    fi
  fi
  # Spared plumbing is harmless unless it binds hardware by itself.
  for path in "${spares[@]}"; do
    n=$(modname "$path")
    [[ $n == snd_soc_core ]] && continue   # its only alias is a software one
    grep -Eq "^alias (usb|pci|hdaudio|acpi|of|i2c|platform|sdw|hid):.* $n\$" "$base/modules.alias" 2>/dev/null &&
      echo "   CAN'T: delete $n in $v, another driver needs it." >&2
  done
  # Drivers compiled into the kernel have no file to delete.
  if [[ -f $base/modules.builtin && -f $base/modules.builtin.modinfo ]]; then
    local welded=""
    while read -r path; do
      n=$(modname "$path")
      tr '\0' '\n' < "$base/modules.builtin.modinfo" | grep -Eq "^$n\.alias=(usb|pci|hdaudio|acpi|of|i2c|sdw):" && welded+=" $n"
    done < <(grep -E '(^|/)(sound|drivers/media|drivers/staging/media)/' "$base/modules.builtin" | grep -Ev 'drivers/media/(cec|rc)/')
    [[ -n $welded ]] && echo "   CAN'T: delete$welded in $v, compiled into the kernel." >&2
  fi
  return $rc
}

((${#VERSIONS[@]})) || for d in "$MODDIR"/*/; do [[ -d $d ]] && VERSIONS+=("$(basename "$d")"); done
status=0
((${#VERSIONS[@]})) || { echo "CAN'T: no /lib/modules here, nothing to delete." >&2; exit 1; }
for v in "${VERSIONS[@]}"; do kill_kernel "$v" || status=1; done
exit $status
