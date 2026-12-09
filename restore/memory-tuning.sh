#!/usr/bin/env bash
# memory-tuning.sh: an out-of-memory guard (earlyoom), a capped /tmp and an extra swap file.
#
#   ./restore/memory-tuning.sh                     apply (asks for sudo once)
#   ./restore/memory-tuning.sh --dry-run           show every change, touch nothing
#   ./restore/memory-tuning.sh --swapfile-size=8g  size of the extra swap file (default 16g)
#   ./restore/memory-tuning.sh --no-swapfile       skip the swap file step
#
# What it does and why (details in restore/README.md, section "Memory tuning"):
#   earlyoom   ends the biggest hog before the desktop freezes; protects umbriel and noctalia
#   /tmp       capped at 4 GB so big files in /tmp cannot eat all the RAM
#   swap file  16 GB file on its own btrfs subvolume (@swap, mounted at /swap), priority 10, so it is used before
#              the swap partition and the partition stays free for hibernation. Needs a btrfs root.
# It deliberately does NOT add zram: the kernel already has zswap on (compressed swap in RAM in front of
# the disk swap), and running zram next to a disk swap is discouraged.
# Every file it replaces is copied to <file>.bak-<date> first. Undo = delete the file it created.
set -u

DRY=0
NO_SWAPFILE=0
SWAP_SIZE=16g
for a in "$@"; do
  case "$a" in
    --dry-run) DRY=1;;
    --no-swapfile) NO_SWAPFILE=1;;
    --swapfile-size=*) SWAP_SIZE="${a#*=}"
      [[ "$SWAP_SIZE" =~ ^[0-9]+[gG]$ ]] || { echo "bad size '$SWAP_SIZE' (use whole gigabytes, e.g. 16g)"; exit 1; };;
    -h|--help) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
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

# ---------- 3. extra swap file ----------
step "3. extra swap file ($SWAP_SIZE, own btrfs subvolume @swap mounted at /swap)"
SWAPFILE=/swap/swapfile
# append LINE to FILE as root (dry-run: only print it)
append_root() {
  if ((DRY)); then say "  [dry-run] append to $2: $1"; else say "  appending to $2"; printf '%s\n' "$1" | sudo tee -a "$2" >/dev/null; fi
}
if ((NO_SWAPFILE)); then
  say "  skipped (--no-swapfile)"
elif [[ "$(findmnt -no FSTYPE / 2>/dev/null)" != btrfs ]]; then
  say "  skipped: the root filesystem is not btrfs (this step is written for btrfs)"
elif swapon --show=NAME --noheadings 2>/dev/null | grep -qx "$SWAPFILE" && grep -qE '^/swap/swapfile[[:space:]]' /etc/fstab; then
  say "  ok       $SWAPFILE is active and in /etc/fstab"
else
  ROOT_UUID="$(findmnt -no UUID / 2>/dev/null)"
  ROOT_DEV="$(findmnt -no SOURCE / 2>/dev/null | sed 's/\[.*//')"
  FREE_GB="$(df -BG --output=avail / 2>/dev/null | tail -1 | tr -dc '0-9')"
  NEED_GB=$(( ${SWAP_SIZE%[gG]} + 20 ))
  if [[ -z "$ROOT_UUID" || -z "$ROOT_DEV" ]]; then
    fail "swap file: could not read the root device from findmnt"
  elif ((DRY == 0)) && (( ${FREE_GB:-0} < NEED_GB )); then
    fail "swap file: only ${FREE_GB:-?} GB free, need at least $NEED_GB GB (size + 20 GB spare)"
  else
    FSTAB_CHANGED=0
    # a) the @swap subvolume (top level of the disk, next to @ and @home), so Snapper never snapshots it
    if ! mountpoint -q /swap; then
      if ((DRY)); then
        say "  [dry-run] mount the top level of $ROOT_DEV, create @swap if missing, unmount it"
      else
        TOP="$(mktemp -d)"
        if sudo mount -o subvolid=5 "$ROOT_DEV" "$TOP"; then
          sudo btrfs subvolume show "$TOP/@swap" >/dev/null 2>&1 || sudo btrfs subvolume create "$TOP/@swap" || fail "swap file: could not create @swap"
          sudo umount "$TOP"
        else
          fail "swap file: could not mount the top level of $ROOT_DEV"
        fi
        rmdir "$TOP" 2>/dev/null
      fi
      run sudo mkdir -p /swap
      if ! grep -qE '[[:space:]]/swap[[:space:]]' /etc/fstab; then
        run sudo cp /etc/fstab "/etc/fstab.bak-swap-$STAMP"
        append_root "UUID=$ROOT_UUID /swap btrfs rw,relatime,compress=zstd:3,ssd,discard=async,space_cache=v2,subvol=/@swap,nofail 0 0" /etc/fstab
        FSTAB_CHANGED=1
      fi
      run sudo systemctl daemon-reload
      run sudo mount /swap || fail "swap file: could not mount /swap"
    fi
    # b) the file itself: preallocated, no copy-on-write, no compression (mkswapfile does all three)
    if ((DRY)) || ! sudo test -e "$SWAPFILE"; then
      run sudo btrfs filesystem mkswapfile --size "$SWAP_SIZE" --uuid clear "$SWAPFILE" || fail "swap file: mkswapfile failed"
    fi
    # c) switch it on now, ahead of the swap partition (higher priority = used first)
    swapon --show=NAME --noheadings 2>/dev/null | grep -qx "$SWAPFILE" || run sudo swapon --priority 10 "$SWAPFILE" || fail "swap file: swapon failed"
    # d) and at every boot
    if ! grep -qE '^/swap/swapfile[[:space:]]' /etc/fstab; then
      ((FSTAB_CHANGED)) || run sudo cp /etc/fstab "/etc/fstab.bak-swap-$STAMP"
      append_root "$SWAPFILE none swap defaults,pri=10,nofail 0 0" /etc/fstab
      FSTAB_CHANGED=1
    fi
    # e) a bad fstab can stop the machine booting: check it, put the backup back if it has real errors
    #    (the "target specified more than once" and "is a regular file" warnings are normal for swap files)
    if ((FSTAB_CHANGED && !DRY)); then
      CHECK="$(sudo findmnt --verify --tab-file /etc/fstab 2>&1)"
      if grep -qE '[1-9][0-9]* parse errors|, [1-9][0-9]* errors' <<<"$CHECK"; then
        sudo cp "/etc/fstab.bak-swap-$STAMP" /etc/fstab
        fail "swap file: fstab check failed, the old fstab was restored (swap file stays active until reboot)"
      else
        run sudo systemctl daemon-reload
      fi
    fi
  fi
fi

# ---------- result ----------
step "Result"
if ((DRY)); then say "  DRY RUN: nothing was changed."; else
  say "  zswap (already on): $(cat /sys/module/zswap/parameters/enabled)  compressor $(cat /sys/module/zswap/parameters/compressor)"
  say "  earlyoom:    $(systemctl is-active earlyoom.service)"
  say "  /tmp:        $(findmnt -no SIZE /tmp)"
  say "  swap:        $(swapon --show=NAME,SIZE,PRIO --noheadings | awk '{printf "%s %s (prio %s); ", $1, $2, $3}')"
fi
if ((${#FAILED[@]})); then say ""; say "Needs attention:"; printf '  - %s\n' "${FAILED[@]}"; fi
exit 0
