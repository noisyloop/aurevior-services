#!/usr/bin/env bash
# Runs killav against a fake module tree. Touches nothing outside a temp dir.
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0; ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=1; fi; }
mkdir -p "$T/bin" "$T/log"
# Stand-in depmod: drops map entries whose files are gone.
cat > "$T/bin/depmod" <<'S'
#!/usr/bin/env bash
[[ $1 == -b ]] && { r=$2; shift 2; }; b=$r/lib/modules/$1
while IFS= read -r l; do [[ -f $b/${l%%:*} ]] && echo "$l"; done < "$b/modules.dep" > "$b/x"; mv "$b/x" "$b/modules.dep"
S
printf '#!/bin/sh\necho "$@" >> "%s/log/initramfs"\n' "$T" > "$T/bin/update-initramfs"
chmod +x "$T"/bin/*; export PATH=$T/bin:$PATH
V=6.1.0-test B=$T/r/lib/modules/6.1.0-test K=kernel/drivers
seed() { while IFS= read -r l; do f=${l%%:*}; mkdir -p "$B/$(dirname "$f")"; touch "$B/$f"; done <<<"$1"; echo "$1" > "$B/modules.dep"; }
TREE="$K/media/usb/uvc/uvcvideo.ko.zst: $K/media/v4l2-core/videodev.ko.zst
$K/media/v4l2-core/videodev.ko.zst:
$K/media/cec/core/cec.ko.zst: $K/media/rc/rc-core.ko.zst
$K/media/rc/rc-core.ko.zst:
$K/gpu/drm/i915/i915.ko.zst: $K/media/cec/core/cec.ko.zst $K/media/rc/rc-core.ko.zst
$K/platform/x86/thinkpad_acpi.ko.zst: kernel/sound/core/snd.ko.zst
$K/net/e1000e.ko.zst:
kernel/sound/core/snd.ko.zst:
kernel/sound/core/snd-pcm.ko.zst: kernel/sound/core/snd.ko.zst
kernel/sound/pci/hda/snd-hda-intel.ko.zst: kernel/sound/core/snd-pcm.ko.zst kernel/sound/core/snd.ko.zst
updates/dkms/v4l2loopback.ko.zst: $K/media/v4l2-core/videodev.ko.zst
updates/dkms/nvidia.ko.zst:"
seed "$TREE"
run() { "$here/linux/killav.sh" --root "$T/r" "$@" >"$T/out" 2>&1; }
run --dry-run; ok "dry run deletes nothing" '[[ -f $B/$K/media/usb/uvc/uvcvideo.ko.zst ]]'
run; rc=$?
ok "exit 0" '((rc==0))'
ok "webcam driver gone" '[[ ! -e $B/$K/media/usb/uvc/uvcvideo.ko.zst ]]'
ok "mic driver gone" '[[ ! -e $B/kernel/sound/pci/hda/snd-hda-intel.ko.zst ]]'
ok "dkms camera gone" '[[ ! -e $B/updates/dkms/v4l2loopback.ko.zst ]]'
ok "GPU keeps cec" '[[ -f $B/$K/media/cec/core/cec.ko.zst && -f $B/$K/gpu/drm/i915/i915.ko.zst ]]'
ok "thinkpad_acpi keeps snd" '[[ -f $B/kernel/sound/core/snd.ko.zst ]]'
ok "bystanders untouched" '[[ -f $B/$K/net/e1000e.ko.zst && -f $B/updates/dkms/nvidia.ko.zst ]]'
ok "block list normalised" 'grep -qx "install snd_hda_intel /bin/false" "$T/r/etc/modprobe.d/aurevior.conf"'
ok "spared module not blocked" '! grep -q "install snd /" "$T/r/etc/modprobe.d/aurevior.conf"'
ok "initramfs rebuilt once" '(( $(wc -l < "$T/log/initramfs") == 1 ))'
run; ok "second run is a no-op" '(( $(wc -l < "$T/log/initramfs") == 1 ))'
seed "$TREE"; run --no-initramfs $V
ok "kernel update re-deleted" '[[ ! -e $B/$K/media/usb/uvc/uvcvideo.ko.zst ]]'
ok "hook leaves initramfs to the packager" '(( $(wc -l < "$T/log/initramfs") == 1 ))'
seed "$TREE"; rm "$B/modules.dep"; printf '#!/bin/sh\nexit 1\n' > "$T/bin/depmod"; run
ok "no module map: refuses to guess" '[[ $? -ne 0 || -f $B/$K/media/usb/uvc/uvcvideo.ko.zst ]] && grep -q "CAN.T" "$T/out"'
exit $fails
