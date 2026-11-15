#!/usr/bin/env bash
# memory-tuning.sh: an out-of-memory guard (earlyoom) and a capped /tmp.
#
#   ./restore/memory-tuning.sh             apply (asks for sudo once)
#   ./restore/memory-tuning.sh --dry-run   show every change, touch nothing
#
# What it does and why (details in restore/README.md, section "Memory tuning"):
#   earlyoom   ends the biggest hog before the desktop freezes; protects umbriel and noctalia
#   /tmp       capped at 4 GB so big files in /tmp cannot eat all the RAM
# It deliberately does NOT add zram: the kernel already has zswap on (compressed swap in RAM in front of
# the disk swap), and running zram next to a disk swap partition is discouraged.
# Every file it replaces is copied to <file>.bak-<date> first. Undo = delete the file it created.
set -u

DRY=0
for a in "$@"; do
  case "$a" in
    --dry-run) DRY=1;;
    -h|--help) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
    *) echo "unknown option: $a"; exit 1;;
  esac
done
STAMP="$(date +%F-%H%M)"
FAILED=()
say()  { printf '%s\n' "$*"; }
step() { say ""; say "==> $*"; }
fail() { FAILED+=("$*"); say "  ! $*"; }
run()  { if ((DRY)); then say "  [dry-run] $*"; else say "  \$ $*"; "$@"; fi; }

# write_root FILE CONTENT : create or replace a root-owned file, keeping a backup of the old one
write_root() {
  local f="$1" content="$2"
  if [[ -f "$f" ]] && [[ "$(cat "$f")" == "$content" ]]; then say "  ok       $f (already correct)"; return 0; fi
  if [[ -f "$f" ]]; then run sudo cp "$f" "$f.bak-$STAMP"; fi
  if ((DRY)); then say "  [dry-run] write $f:"; printf '%s\n' "$content" | sed 's/^/             | /'
  else say "  writing  $f"; printf '%s\n' "$content" | sudo tee "$f" >/dev/null; fi
}

if ! ((DRY)); then
  [[ $EUID -ne 0 ]] || { echo "Run as your normal user, not root (sudo is called when needed)."; exit 1; }
  sudo -v || { echo "sudo is required."; exit 1; }
fi

# ---------- 1. earlyoom ----------
step "1. earlyoom (out-of-memory guard)"
pacman -Q earlyoom >/dev/null 2>&1 || run sudo pacman -S --needed earlyoom
# --avoid replaces earlyoom's built-in list, so the usual ones are included. Names are process names (15 chars max).
write_root /etc/default/earlyoom "EARLYOOM_ARGS=\"-r 3600 --avoid '(^|/)(init|Xorg|Xwayland|sshd|umbriel|noctalia|pipewire|wireplumber|pipewire-pulse|systemd|dbus-broker|gnome-keyring-d|greetd)\$' --prefer '(^|/)(ffmpeg|obs|Isolated Web Co|Web Content)\$'\""
run sudo systemctl enable --now earlyoom.service || fail "could not enable earlyoom"
run sudo systemctl restart earlyoom.service

# ---------- 2. /tmp cap ----------
step "2. /tmp capped at 4 GB"
if grep -qE '^[^#]*[[:space:]]/tmp[[:space:]]' /etc/fstab; then
  say "  /etc/fstab already has a /tmp line: leaving it alone"
else
  run sudo cp /etc/fstab "/etc/fstab.bak-$STAMP"
  if ((DRY)); then say "  [dry-run] append to /etc/fstab: tmpfs /tmp tmpfs rw,nodev,nosuid,size=4G,mode=1777 0 0"
  else printf 'tmpfs\t/tmp\ttmpfs\trw,nodev,nosuid,size=4G,mode=1777\t0 0\n' | sudo tee -a /etc/fstab >/dev/null; fi
  # a bad fstab can stop the machine booting: check it, and put the backup back if it is not valid
  if ! ((DRY)); then
    if ! sudo findmnt --verify --tab-file /etc/fstab >/dev/null 2>&1; then
      sudo cp "/etc/fstab.bak-$STAMP" /etc/fstab; fail "fstab check failed: the old fstab was restored, /tmp cap NOT applied"
    fi
  fi
fi
run sudo systemctl daemon-reload   # make systemd re-read the edited /etc/fstab
run sudo mount -o remount,size=4G /tmp || fail "could not resize /tmp now (it applies at the next boot)"

# ---------- result ----------
step "Result"
if ((DRY)); then say "  DRY RUN: nothing was changed."; else
  say "  zswap (already on): $(cat /sys/module/zswap/parameters/enabled)  compressor $(cat /sys/module/zswap/parameters/compressor)"
  say "  earlyoom:    $(systemctl is-active earlyoom.service)"
  say "  /tmp:        $(findmnt -no SIZE /tmp)"
fi
if ((${#FAILED[@]})); then say ""; say "Needs attention:"; printf '  - %s\n' "${FAILED[@]}"; fi
exit 0
