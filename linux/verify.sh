#!/usr/bin/env bash
# Tries the mic and camera. Exit 0 = dead, 1 = STILL ALIVE.
set -uo pipefail
SYS=${AUREVIOR_SYS:-/sys} DEV=${AUREVIOR_DEV:-/dev}
boot=0; [[ ${1:-} == --boot ]] && boot=1
shopt -s nullglob
alive=()
if [[ $SYS == /sys && $EUID -eq 0 ]]; then
  # Give the hardware every chance to come back.
  for m in uvcvideo snd_hda_intel snd_usb_audio snd_soc_dmic; do modprobe -q "$m" 2>/dev/null; done
  command -v udevadm >/dev/null && { udevadm trigger --action=add; udevadm settle --timeout=30; }
fi
for v in "$SYS"/class/video4linux/video*; do
  drv=$(basename "$(readlink -f "$v/device/driver" 2>/dev/null)")
  alive+=("camera: /dev/${v##*/} ($(cat "$v/name" 2>/dev/null), driver ${drv:-?})")
done
for p in "$DEV"/snd/pcm*c; do   # trailing c = capture
  d=${p##*/pcmC}; card=${d%%D*}
  heard=
  if command -v arecord >/dev/null && [[ $DEV == /dev ]]; then
    n=${d#*D}; n=${n%c}
    timeout 5 arecord -q -D "plughw:$card,$n" -d 1 -t raw /dev/null 2>/dev/null && heard=", and it just recorded a second"
  fi
  alive+=("mic: $p ($(cat "$SYS/class/sound/card$card/id" 2>/dev/null)$heard)")
done
report() {
  if ((${#alive[@]})); then echo "STILL ALIVE"; printf '  %s\n' "${alive[@]}"
  else echo "Mic: dead. Camera: dead. We checked for a pulse."; fi
  echo "au revoir."
}
if ((boot)); then
  report | tee /var/lib/aurevior/verdict
  chmod 644 /var/lib/aurevior/verdict
  rm -f /var/lib/aurevior/pending /etc/systemd/system/multi-user.target.wants/aurevior-verify.service /etc/systemd/system/aurevior-verify.service
else report; fi
((${#alive[@]} == 0))
