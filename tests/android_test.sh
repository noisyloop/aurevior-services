#!/usr/bin/env bash
# Runs the Android modes against a fake adb. Needs "script" for a terminal.
here=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; export T; fails=0
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=1; fi; }
mkdir "$T/bin"; cat > "$T/bin/adb" <<'S'
#!/usr/bin/env bash
[[ $1 == -d ]] || { echo "NOT USB ONLY" >> "$T/calls"; exit 1; }; shift; echo "$*" >> "$T/calls"; [[ $1 == shell ]] && shift
case "$*" in
  get-state) [[ -e $T/unplugged ]] && exit 1; echo device ;;
  *manufacturer) echo Fakesung ;; *product.model) echo F-100 ;; *product.device) echo fake1 ;; *version.sdk) echo 34 ;;
  *device_name) printf 'Old Phone\r\n' ;; *boot_completed) echo 1 ;; *crypto.state) cat "$T/crypto" ;;
  "df -h /data") printf 'x\n/dev/x 110G 1 1\n' ;;
  "pm list packages"*) sed 's/^/package:/' "$T/pkgs" ;;
  "pm uninstall --user 0 com.miui.analytics") echo "Failure [DELETE_FAILED_INTERNAL_ERROR]" ;;
  "pm uninstall --user 0 "*) sed -i "/^${5}\$/d" "$T/pkgs"; echo Success ;;
  "pm disable-user"*) sed -i "/^${5}\$/d" "$T/pkgs"; echo "Package $5 new state: disabled-user" ;;
  "dumpsys account") cat "$T/accounts" ;;
esac
S
chmod +x "$T/bin/adb"; export PATH=$T/bin:$PATH AUREVIOR_WAIT=0
reset() { : > "$T/calls"; printf 'com.facebook.services\ncom.miui.analytics\ncom.android.phone\n' > "$T/pkgs"; echo encrypted > "$T/crypto"; : > "$T/accounts"; rm -f "$T/unplugged"; }
run() { printf '%s\n' "$1" | script -qec "'$here/aurevior' android $2" /dev/null > "$T/out" 2>&1; }
reset; run nope bleach;          ok "wrong name changes nothing" '! grep -Eq "uninstall|disable|enable|reboot" "$T/calls"'
reset; run "Old Phone" bleach
ok "junk removed, phone app kept" '[[ $(cat "$T/pkgs") == com.android.phone ]]'
ok "mic and camera cut" 'grep -q "enable 0 microphone" "$T/calls" && grep -q "enable 0 camera" "$T/calls"'
ok "warns about calls" 'grep -q "Nobody hears you" "$T/out"'
ok "reports dead" 'grep -q "Junk: dead" "$T/out"'
ok "USB only" '! grep -q "NOT USB" "$T/calls"'
reset; run "Old Phone" "bleach --keep-mic"; ok "--keep-mic keeps the mic" '! grep -q sensor_privacy "$T/calls"'
reset; echo '    Account {name=me@example.com, type=com.google}' > "$T/accounts"; run "" nuke
ok "nuke stops while signed in" 'grep -q "still signed in: Google" "$T/out" && ! grep -q "Erase all data" "$T/out"'
ok "account name not printed" '! grep -q me@example "$T/out"'
reset; echo unencrypted > "$T/crypto"; run "" nuke; ok "nuke stops if unencrypted" 'grep -q STOP "$T/out" && ! grep -q "Erase all data" "$T/out"'
reset; run "" nuke; ok "nuke shows the erase steps" 'grep -q "Erase all data" "$T/out"'
reset; touch "$T/unplugged"; run "" bleach; ok "no device: says how to connect" 'grep -q "USB debugging" "$T/out"'
exit $fails
