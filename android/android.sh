# Sourced by ./aurevior. Runs on your computer, talks to one Android device over USB.
# Works in macOS's old bash too. "adb -d" only ever talks to USB, never Wi-Fi.
a() { adb -d shell "$@" </dev/null 2>/dev/null | tr -d '\r'; }

find_device() {
  command -v adb >/dev/null || die "Install adb first: https://developer.android.com/tools/releases/platform-tools"
  [ "$(adb -d get-state 2>/dev/null | tr -d '\r')" = device ] || die "I need exactly one Android on a USB cable.
      Turn on USB debugging (Settings > Developer options), plug it in, tap Allow on its screen."
  MODEL="$(a getprop ro.product.manufacturer) $(a getprop ro.product.model)"
  NAME=$(a settings get global device_name)
  case $NAME in ''|null) NAME=$(a getprop ro.product.model) ;; esac
  SDK=$(a getprop ro.build.version.sdk)
  DISK=$(a df -h /data | awk 'NR==2{print $2}')
}
who() { echo "   name   $NAME"; echo "   model  $MODEL"; echo "   disk   ${DISK:-unknown}"; }

junk_present() {   # preinstalled packages that are on the junk list
  a pm list packages -s | sed 's/^package://' | grep -Fxf <(sed 's/#.*//; s/[[:space:]]//g; /^$/d' "$HERE/lists/android-junk.txt")
}

android_bleach() {
  local junk p out left i
  find_device; junk=$(junk_present)
  echo; loud "BLEACH"; who
  if [ -n "$junk" ]; then echo "$junk" | sed 's/^/   dies   /'; else echo "   dies   nothing, no known junk on it"; fi
  if ((KEEP_MIC)); then echo "   mic    stays on"
  elif [ "${SDK:-0}" -ge 31 ] 2>/dev/null; then
    echo "   mic    ${B}mic and camera off. Nobody hears you on calls${N} until you turn the mic on in Quick Settings."
    echo "          Need this phone for calls? Walk away and add --keep-mic."
  fi
  echo "   then   it restarts"
  confirm "$NAME"

  loud "Junk"
  for p in $junk; do
    out=$(a pm uninstall --user 0 "$p")
    case $out in
      *Success*) zap "$p" ;;
      *) out=$(a pm disable-user --user 0 "$p")
         case $out in *disabled*) zap "$p (couldn't delete it, so it's switched off)" ;; *) cant "remove $p" ;; esac ;;
    esac
  done
  [ -z "$junk" ] || cant "delete the factory copies. A factory reset brings them back; run me again after one."

  if ! ((KEEP_MIC)); then
    loud "Mic and camera"
    if [ "${SDK:-0}" -ge 31 ] 2>/dev/null; then
      for p in microphone camera; do
        if adb -d shell cmd sensor_privacy enable 0 $p </dev/null >/dev/null 2>&1; then echo "   asked Android to cut the $p"
        else cant "switch off the $p from here. Use Quick Settings"; fi
      done
    else cant "switch them off, that needs Android 12. Remove their permission from each app"; fi
  fi

  loud "Restarting to check for a pulse"
  adb -d reboot </dev/null; sleep "${AUREVIOR_WAIT:-15}"
  for i in $(seq 60); do [ "$(a getprop sys.boot_completed)" = 1 ] && break; sleep "${AUREVIOR_WAIT:-3}"; done
  if [ "$(a getprop sys.boot_completed)" != 1 ]; then cant "see it after the restart. Unlock it and run me again to check"; aurevoir; return 1; fi
  left=$(for p in $junk; do a pm list packages -e | grep -Fx "package:$p"; done | sed 's/^package:/  /')
  if [ -n "$left" ]; then printf '%s\n%s\n' "${R}STILL ALIVE${N}" "$left"; else echo "   Junk: dead."; fi
  ((KEEP_MIC)) || echo "   Mic and camera: open the camera and record a video. Black and silent means dead."
  aurevoir; [ -z "$left" ]
}

android_nuke() {
  local accounts
  find_device
  echo; loud "NUKE (getting it ready to sell or give away)"; who; echo
  # Factory Reset Protection locks the next owner out if an account is left behind.
  accounts=$(a dumpsys account | grep -Eo 'Account \{name=.*, type=(com\.google|com\.osp\.app\.signin|com\.xiaomi)\}' | sed 's/.*type=//; s/}//' | sort -u)
  if [ -n "$accounts" ]; then
    echo "$accounts" | sed 's/com\.google/Google/; s/com\.osp\.app\.signin/Samsung/; s/com\.xiaomi/Xiaomi/; s/^/   still signed in: /'
    a am start -a android.settings.SYNC_SETTINGS >/dev/null
    echo "   Sign out of those on the phone first, then run me again."
    echo "   Skip this and the next owner gets a phone locked to you."
    aurevoir; return 1
  fi
  echo "   No Google, Samsung or Xiaomi account found. Have a quick look in Settings to be sure."
  if [ "$(a getprop ro.crypto.state)" != encrypted ]; then
    printf '%s\n' "   ${R}STOP:${N} this device isn't encrypted, so a reset can leave your data recoverable."
    echo "   Turn on encryption in Settings > Security first. If it can't, don't sell it: destroy it."
    aurevoir; return 1
  fi
  echo "   It's encrypted, so the reset makes your old data unreadable."
  a am start -a android.settings.SETTINGS >/dev/null
  cat <<U

   Now, on the device:
   1. Copy off anything you want to keep. There is no undo.
   2. Take out the SIM and the memory card. The reset may not wipe the card.
   3. Settings > System > Reset options > Erase all data, eSIMs too.
      Samsung: General management > Reset > Factory data reset.
   4. When it says hello like a new phone, stop there and switch it off.

   Keeping it? See if LineageOS supports it: https://wiki.lineageos.org/devices/
   (this one is called "$(a getprop ro.product.device)")
U
  aurevoir
}
