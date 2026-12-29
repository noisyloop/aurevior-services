# Sourced by ./aurevior. Reads an iPhone or iPad over USB and guides you.
# It never changes or erases anything: Apple's own erase is the good one.
i() { ideviceinfo "$@" </dev/null 2>/dev/null; }

read_phone() {   # sets KIND; everything else is optional, the guide works without a phone
  local n; NAME='' KIND='' OLD=0 LINUX=0
  if ! command -v ideviceinfo >/dev/null; then echo "   (Install libimobiledevice and plug it in, and I'll check it for you.)"; return; fi
  KIND=$(i -k ProductType)
  if [ -z "$KIND" ]; then echo "   (No iPhone found. Plug in just one, unlock it, tap Trust. The steps work without it too.)"; return; fi
  NAME=$(i -k DeviceName)
  echo "   name   ${NAME:-unknown}"
  echo "   model  $KIND, iOS $(i -k ProductVersion)"
  n=$(i -q com.apple.disk_usage -k TotalDiskCapacity)
  echo "   disk   $([ -n "$n" ] && echo "$((n / 1000000000)) GB" || echo unknown)"
  # A11 chips and older: iPhone 8/X is iPhone10,x. Newer iPads start at iPad8.
  n=${KIND%%,*}; n=${n##*[!0-9]}
  case $KIND in iPhone*) [ "$n" -le 10 ] && OLD=1; [ "$n" -ge 9 ] && [ "$n" -le 10 ] && LINUX=1 ;; iPad*) [ "$n" -le 7 ] && OLD=1 ;; esac
}

iphone_nuke() {
  echo; loud "NUKE (getting it ready to sell or give away)"; read_phone
  if [ -n "$KIND" ]; then
    case $(i -q com.apple.fmip -k IsAssociated) in
      true) printf '%s\n' "   ${Y}Find My is ON.${N} Way 1 below turns it off. Don't skip the password step, or the next owner is locked out." ;;
      false) echo "   Find My is off, as far as I can tell. Check in Settings > your name > Find My." ;;
      *) cant "tell if Find My is on. Way 1 below turns it off either way" ;;
    esac
  fi
  cat <<U

   ${B}1. You have it and know the passcode (use this one)${N}
      Back up what you want to keep. There is no undo.
      Unpair your Apple Watch if you have one.
      Settings > General > Transfer or Reset > Erase All Content and Settings.
      Enter your Apple Account password when it asks: that removes the lock.
      Erase the eSIM too if you're selling. Take out the SIM card.
      This destroys the encryption keys, so your old data can't be read.
      Trading in at an Apple Store? Let them do it with you.

   ${B}2. You forgot the passcode${N}
      iOS 15.2 or later: keep trying until the lock screen offers a reset.
      Older: recovery mode, then Restore from a computer.
      https://support.apple.com/118430
      Afterwards it still wants your Apple Account password if Find My was on.

   ${B}3. You don't have it any more${N}
      https://icloud.com/find > pick it > Erase, then remove it from your account.

   Worked if it says hello in many languages and doesn't ask for your account.
U
  if ((OLD)); then
    echo; echo "   Keeping this one? It's old enough to play with, after erasing:"
    echo "      Jailbreak: https://palera.in"
    ((LINUX)) && echo "      Linux: https://wiki.postmarketos.org/wiki/Apple_Generic_iDevice_(apple-idevice) An experiment, not a phone you can rely on."
    echo "      Selling it? Don't jailbreak it."
  fi
  echo; echo "   I changed nothing on it. The last tap is yours."
  aurevoir
}

iphone_bleach() {
  echo; loud "BLEACH"; read_phone
  cant "delete anything from here, Apple doesn't let a computer do that. On the phone:"
  cat <<U

   ${B}Junk${N}       Settings > General > iPhone Storage. Delete what you don't use.
   ${B}Mic${N}        Settings > Privacy & Security > Microphone. Turn every app off.
   ${B}Camera${N}     Settings > Privacy & Security > Camera. Turn every app off.
              Calls still work. Apple's own Phone and Camera apps aren't covered.
   ${B}Tracking${N}   Settings > Privacy & Security > Tracking. Turn off the requests.
   ${B}Ads${N}        Settings > Privacy & Security > Apple Advertising. Turn it off.
   ${B}Telemetry${N}  Settings > Privacy & Security > Analytics & Improvements. All off.
   ${B}Siri${N}       In Settings, open Siri. Turn off listening and the side button.
U
  echo; echo "   I changed nothing on it."
  aurevoir
}
