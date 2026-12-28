# Shared by every mode. Loud, rude to junk, polite to you.
if [[ -t 1 ]]; then B=$'\e[1m' R=$'\e[1;31m' G=$'\e[1;32m' Y=$'\e[1;33m' N=$'\e[0m'; else B= R= G= Y= N=; fi
loud()  { printf '%s\n' "${B}>> $*${N}"; }
zap()   { printf '%s\n' "${G}   ZAP${N} $*"; }
cant()  { printf '%s\n' "${Y}   CAN'T:${N} $*"; }
die()   { printf '%s\n' "${R}NOPE:${N} $*" >&2; exit 1; }
aurevoir() { printf '\n%s\n' "${B}au revoir.${N}"; }

# On the device in front of you, or not at all. sudo scrubs SSH_CONNECTION,
# so look at who our ancestors are as well.
in_the_open() {
  [[ -t 0 && -t 1 ]] || die "I only work in the open. Run me in a terminal, no pipes, no cron."
  [[ -z ${SSH_CONNECTION:-}${SSH_TTY:-} ]] || die "You're on SSH. Go stand in front of the thing."
  local p=$$ c
  while ((p > 1)); do
    c=$(cat "/proc/$p/comm" 2>/dev/null) || break
    case $c in sshd*|mosh-server|telnetd|in.telnetd|dropbear) die "You're on $c. Go stand in front of the thing." ;; esac
    p=$(awk '/^PPid:/{print $2}' "/proc/$p/status")
  done
  if command -v loginctl >/dev/null && [[ -n ${XDG_SESSION_ID:-} ]]; then
    [[ $(loginctl show-session "$XDG_SESSION_ID" -p Remote --value 2>/dev/null) != yes ]] || die "Remote session. Go stand in front of the thing."
  fi
}

# The one and only question. $1 = exact name to type.
confirm() {
  local answer
  printf '\n%s' "Type ${B}$1${N} to do it. Anything else walks away: "
  IFS= read -r answer || answer=
  [[ $answer == "$1" ]] || { echo "Nothing touched. The junk lives another day."; aurevoir; exit 1; }
}

model_name() {
  local v m; v=$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null); m=$(cat /sys/class/dmi/id/product_name 2>/dev/null)
  [[ -n $m ]] || m=$(tr -d '\0' < /proc/device-tree/model 2>/dev/null)
  echo "${v:+$v }${m:-unknown model}"
}
