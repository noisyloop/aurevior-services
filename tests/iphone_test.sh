#!/usr/bin/env bash
# Runs the iPhone modes against a fake iPhone. Never looks for a real one.
here=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; export T; fails=0
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=1; fi; }
has() { grep -q "$1" "$T/out"; }
mkdir "$T/bin"; cat > "$T/bin/ideviceinfo" <<'S'
#!/usr/bin/env bash
echo "$*" >> "$T/calls"; [[ -e $T/unplugged ]] && exit 1
case "$*" in
  "-k ProductType") cat "$T/kind" ;; "-k DeviceName") echo "Old iPhone" ;; "-k ProductVersion") echo 16.7 ;;
  *TotalDiskCapacity) echo 64000000000 ;; *IsAssociated) cat "$T/fmip" ;;
esac
S
chmod +x "$T/bin/ideviceinfo"; export PATH=$T/bin:$PATH
run() { echo "$2" > "$T/kind"; echo "$3" > "$T/fmip"; "$here/aurevior" iphone "$1" > "$T/out" 2>&1; }
run nuke iPhone10,3 true;  ok "iPhone X: warns Find My is on" 'has "Find My is ON"'
ok "iPhone X: shows jailbreak and Linux" 'has palera.in && has postmarketos'
ok "shows name and size" 'has "Old iPhone" && has "64 GB"'
run nuke iPhone8,1 false;  ok "iPhone 6s: jailbreak but no Linux" 'has palera.in && ! has postmarketos && has "Find My is off"'
run nuke iPhone11,8 "";    ok "iPhone XR: no jailbreak, unknown lock says so" '! has palera.in && has "tell if Find My"'
run nuke iPad7,11 false;   ok "old iPad: jailbreak" 'has palera.in'
run nuke iPad13,1 false;   ok "new iPad: no jailbreak" '! has palera.in'
run bleach iPhone10,3 "";  ok "bleach guide" 'has Microphone && has "changed nothing"'
touch "$T/unplugged"; run nuke x x; ok "no phone: steps still shown" 'has "No iPhone found" && has "Erase All Content" && ! has "tell if"'
ok "only ever reads" '! grep -vqE "^(-q [a-z._]+ )?-k [A-Za-z]+$" "$T/calls"'
exit $fails
