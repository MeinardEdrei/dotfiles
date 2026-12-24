# restore

One command to rebuild your Arch setup after a fresh install.

```bash
cd ~/dotfiles && git pull
./restore/restore.sh
```

Do your normal Arch install first (partitions, btrfs, snapper, bootloader, a user with sudo, internet).
Then clone this repo and run the command above. On a terminal it opens a **numbered menu**: just type numbers
(Enter accepts the default shown in brackets). It asks what to do (restore, preview, save settings, check packages),
which desktop, which optional package groups, whether to enable services and the login screen, and how installs run,
then shows a summary and waits for your OK. Enter your sudo password once and wait.
When it finishes, reboot and run `gh auth login`.

## What it does, in order

1. **Updates the system** (`pacman -Syu`), so a stale mirror cannot break the installs.
2. **Installs every package** in `packages.txt`. Unknown names are reported at the end instead of cancelling the rest.
   AUR packages are built one at a time with `yay` (built first if missing).
3. **Restores your app settings** (GTK, Qt, btop, Dolphin, Cursor settings, `.gitconfig`, ...) from `restore/configs/`.
4. **Links your configs** from this repo into `~/.config`: fish, kitty, nvim, tmux, lazygit, lazydocker, rofi, niri,
   umbriel, noctalia and the wallpapers.
5. **Re-applies your Tide prompt settings** from `configs/tide-settings.fish`. Tide stores its choices in fish's
   untracked `fish_variables`, so they are saved as plain `set -U` lines instead.
6. **Installs plugins**: tmux plugins (tpm) and nvim plugins (lazy.nvim).
7. **Enables services**: NetworkManager, bluetooth, thermald, power-profiles-daemon, ufw, cups, docker (plus the
   `docker` group), paccache, and your weekly dev-cache-cleanup timer.
8. **Sets up the login screen and keyring unlock**: greetd with noctalia-greeter, and the PAM lines that unlock
   gnome-keyring with your login password. It only touches the login manager if noctalia-greeter is installed.
9. **Prints a summary** of anything that failed.

## Options (skip the menu)

With no options on a terminal you get the menu. These options do the same thing without asking:

| Command | What it does |
|---|---|
| `./restore/restore.sh` | Do everything above, unattended |
| `./restore/restore.sh --dry-run` | Show every command, change nothing. **Run this first if you are unsure** |
| `./restore/restore.sh --ask` | Same, but pacman and yay ask before installing (lets you review AUR builds) |
| `./restore/restore.sh --groups=apps,dev` | Optional package groups: `apps`, `dev`, `extras`, `btrfs`. Default: all four |
| `./restore/restore.sh --no-services` / `--no-login` | Skip the services step / the login screen and keyring step |
| `./restore/restore.sh --restore` | Do the full restore without showing the menu |
| `./restore/restore.sh --desktop umbriel\|niri\|both` | Which desktop **packages** to install. Default `umbriel`. Both configs are always linked, so you can switch later |
| `./restore/restore.sh --check` | Which packages are missing, and which installed packages are not in `packages.txt` |
| `./restore/restore.sh --save-configs` | Copy your live app settings **into** the repo, so the next restore has them |

## Choosing a desktop

Umbriel is the default. Niri is kept as a backup you can go back to.

```bash
./restore/restore.sh                      # Umbriel only (default)
./restore/restore.sh --desktop niri       # niri only
./restore/restore.sh --desktop both       # install both, pick one at the login screen
```

- **Packages** differ per choice: `packages.txt` has `@only umbriel` and `@only niri` blocks (`@all` ends a block).
  The noctalia shell, greeter and helpers are shared by both.
- **Configs are always linked** (`~/.config/niri`, `~/.config/umbriel`, `~/.config/noctalia`), even for a desktop you did
  not install. They are plain files, and it keeps noctalia's niri theme hook from warning about a missing `config.kdl`.
- **Switching later** needs no settings restore: run `./restore/restore.sh --desktop both` (or `niri`) to add the packages,
  then pick the session at the login screen.
- **tty1 safety:** `fish/config.fish` only auto-starts `niri-session` on tty1 when niri is installed, so with Umbriel alone
  a tty1 login gives a plain shell (a rescue login if the login screen fails).

## Keeping things in sync

- **Dotfiles you symlink** (fish, kitty, nvim, tmux, niri, umbriel, noctalia, ...): editing them edits the repo directly.
  Just `git commit` and `git push`.
- **Tide prompt**: after you run `tide configure` or change a `tide_*` setting, run `./restore/restore.sh --save-configs`
  and commit, otherwise a reinstall brings back the default prompt.
- **App settings that apps rewrite themselves** (GTK, Kvantum, qt5ct/qt6ct, btop, Dolphin, ...): these are copies, not symlinks.
  After you change them, run `./restore/restore.sh --save-configs`, then commit.
- **Packages**: add a line to `packages.txt` when you install something you want to keep, and remove it when you drop one.
  `--check` shows what you forgot.

To track another setting, add its path (relative to `~/.config`) to the `TRACKED` list at the top of `restore.sh`.

## What it does not do

- **Partitions, btrfs, snapper, the bootloader.** You set those up during the install; this never touches them.
- **Personal files**: Documents, projects, browser profiles, SSH and GPG keys, Claude and Cursor memories.
  Restore those from your backup separately.
- **Logins**: sign in again to Claude, Cursor, GitHub (`gh auth login`) and similar. No tokens are stored here.
- **OBS Studio settings**: left out on purpose, its config holds a websocket password.

## Troubleshooting: an app keeps logging you out

**Symptom:** Claude Desktop (or another Electron or Chromium app) forgets your sign-in every time you restart it.
Its log says `safeStorage ... isEncryptionAvailable=false ... backend=basic_text`.

**Cause:** these apps pick a keyring from the desktop's name. Under Umbriel `XDG_CURRENT_DESKTOP` is `umbriel`, which they
do not recognise, so they skip gnome-keyring and cannot save secrets. The keyring itself is fine.

**Fix:** tell the app to use the keyring with `--password-store=gnome-libsecret`. This repo already saves it for the apps
that need it, and `restore.sh` puts the files back:

| App | File in `~/.config` |
|---|---|
| Claude Desktop | `claude-desktop-flags.conf` |
| Chrome | `chrome-flags.conf` |
| VS Code / Code-OSS | `code-flags.conf` |

If another app does the same thing, add the flag to that app's own flags file. Obsidian reads
`~/.config/obsidian/user-flags.conf` and Discord reads `~/.config/discord-flags.conf`. Then add the file name to the
`TRACKED` list in `restore.sh`, run `./restore/restore.sh --save-configs`, and commit.
The flag only applies when the app starts, so quit it completely and sign in once after the first fix.

## Memory tuning

`restore/memory-tuning.sh` (run by `restore.sh`, or on its own: `./restore/memory-tuning.sh`, add `--dry-run` to preview):

- **earlyoom (out-of-memory guard).** A small service that watches free memory and swap. When both run very low it ends the
  single biggest hog *before* the desktop freezes, instead of waiting for the kernel's last-resort killer. It is told never to
  pick `umbriel`, `noctalia`, `pipewire`, `wireplumber` and a few core services, and to prefer `ffmpeg`, `obs` and browser
  tab processes. Settings: `/etc/default/earlyoom`.
- **/tmp capped at 4 GB.** `/tmp` is a RAM disk (half your RAM by default). The cap stops one big file from eating memory the
  apps need. One line in `/etc/fstab`; the script checks the file and restores the backup if the check fails.
- **Extra swap file (16 GB, btrfs only).** The 8 GB swap partition is too small for a heavy browser plus dev tools, so the script
  adds a 16 GB file (24 GB total). It lives on its own btrfs subvolume `@swap`, created at the top level next to `@` and `@home`
  and mounted at `/swap`. A subvolume holding an active swap file cannot be snapshotted, and keeping it out of `@` means Snapper
  never touches it. The file gets priority 10 (the partition keeps -1), so cold pages go to the file first and the partition stays
  mostly free: hibernation writes its image to the partition and needs free space there. `btrfs filesystem mkswapfile` makes the file
  preallocated, no-COW and uncompressed. Both fstab lines use `nofail`, so a problem cannot block boot.
  It skips itself on a non-btrfs root, when it is already set up, or when there is less free disk than the size plus 20 GB.
  Options: `--swapfile-size=8g` (whole gigabytes) and `--no-swapfile`.
  Swap does not free RAM that is in active use. It lets the kernel park cold memory and delays out-of-memory kills.
  The larger the swap, the longer a runaway process can slow the machine before earlyoom acts.
- **No zram, on purpose.** The kernel already has **zswap** on (compressed swap in RAM in front of the disk swap, zstd, pool up
  to 20% of RAM). Running zram next to a disk swap is discouraged because cold pages stay in fast RAM while the working
  set spills to disk. Check zswap with `grep -r . /sys/module/zswap/parameters`.

Undo: delete `/etc/default/earlyoom` and disable the service (`sudo systemctl disable --now earlyoom`), and remove the `/tmp` line
from `/etc/fstab` (a backup `/etc/fstab.bak-<date>` is kept). To remove the swap file: `sudo swapoff /swap/swapfile` (only when the
RAM and other swap can hold its contents), delete its line and the `/swap` line from `/etc/fstab`, `sudo umount /swap`, mount the
top level (`sudo mount -o subvolid=5 /dev/nvme0n1p3 /mnt`), `sudo btrfs subvolume delete /mnt/@swap`, `sudo umount /mnt`.

Check it after a reboot with `swapon --show`: the partition (priority -1) and `/swap/swapfile` (priority 10) should both be listed.

Hibernation is separate and not set up here (it needs `resume=` on the kernel command line). The `resume=` target should stay the
partition, not the swap file, because a btrfs swap file needs a resume offset that can change if the file is ever moved.

### `heavy`: run a big job without freezing the desktop

A fish function (`fish/functions/heavy.fish`) that runs any command inside a limited box: at most about 6 of 12 cores, lowest
CPU priority, idle disk priority, memory 6 GB soft / 8 GB hard.

```fish
heavy ffmpeg -i in.mp4 -c:v dnxhd -profile:v dnxhr_lb out.mov
HEAVY_CPU=400 HEAVY_MEM=4G heavy some-command       # tighter limits for this run
```

Use it for conversions and encodes. A long `ffmpeg` job once used about 970% CPU, starved the compositor and Noctalia, and
Noctalia disappeared.

## Troubleshooting: shutdown takes about 1.5 to 2 minutes

**Symptom:** after you choose shutdown the screen sits there for about 90 seconds before the laptop powers off.

**Cause:** systemd waits up to 90 s (`DefaultTimeoutStopSec`) for every process to exit. Some tmux panes (`fish` shells and
`nvim`) did not exit when asked, so systemd waited the full time and then killed them. The journal shows it:
`journalctl -b -1 | grep "Stopping timed out"` lists the scopes (`tmux-spawn-....scope`) that held things up.

**Fix:** `systemd/user.conf.d/10-stop-timeout.conf` sets `DefaultTimeoutStopSec=15s` for your user session, so a stuck pane
costs at most 15 s. `restore.sh` links it to `~/.config/systemd/user.conf.d/`. It applies from the next login.
Your tmux sessions are saved separately (5-minute timer and `tmux-save.service`), so shortening the wait loses very little.
To undo, delete `~/.config/systemd/user.conf.d/10-stop-timeout.conf`.

## Troubleshooting: tmux sessions did not come back

**Symptom:** after a reboot tmux starts with one empty session instead of all your sessions.

**Cause (Nov 29):** the saved state had shrunk to a single empty session. Continuum's auto-restore did not run at
startup, five minutes later the autosave timer saved the new, empty server, and from then on every restore loaded the
empty file. Continuum skips the restore when it sees other `tmux` processes at startup, and `config.fish` runs a few
(`tmux show-env`, `display-message`) as the first pane starts. That race is the likely trigger, but it was not reproduced.

**What is in place now** (files in `tmux/`):
- `restore-on-start.sh` is run in the background by `tmux.conf`. Two seconds after a **new** tmux server starts, it restores
  the saved sessions if only one pane exists. Continuum's own auto-restore is switched off (`@continuum-restore 'off'`).
- `autosave-guard.sh` is what `tmux-autosave.service` runs every 5 minutes. If the tmux server is younger than 20 minutes and
  the new save has less than half the panes of the previous one, it keeps the previous save as `last` and sets the new one
  aside as `skipped-fresh-server.txt.skipped` (the journal says "guard: kept ...").

**Recovering by hand:** saves are in `~/.local/share/tmux/resurrect/`. Point `last` at a good file, then restore into the
running server (existing sessions are kept):

```bash
ln -sfn tmux_resurrect_YYYYMMDDTHHMMSS.txt ~/.local/share/tmux/resurrect/last
tmux run-shell ~/.config/tmux/plugins/tmux-resurrect/scripts/restore.sh
```

Check a save with `grep -c '^pane' <file>` (number of panes). Nvim and dev servers are not restored, only shells and their folders.

## Troubleshooting: the laptop hangs after opening the lid (Wi-Fi firmware)

**Symptom:** after opening the lid, apps (browser, terminal, btop) do not open or hang, and a reboot or shutdown takes
minutes because `NetworkManager` and `docker` cannot be stopped. `journalctl -b -1` is full of `rtw89_8852ce` lines:
`SER catches error: 0x4000`, `c2h reg timeout`, `failed to leave lps state`, `firmware failed to ack for leaving ps mode`.
Seen on Dec 18 (Tagaytay, phone hotspot) and again on Dec 24. Tell-tale in the log: `Processes still around after SIGKILL`.

**Cause:** the Realtek RTL8852CE Wi-Fi card (HP ProBook 440 G10). The firmware in `linux-firmware-realtek 20261124-1` crashes
when the card leaves low-power mode, mostly right after a resume from sleep, and the driver then loops on recovery
(thousands of error lines per boot, a busy `kworker`, sometimes a kernel oops in `rtw89_entity_recalc`). Reported by others on
Arch and NixOS. The firmware package changed on Nov 27 and the errors began by Nov 29. No fixed package was available on Dec 24.
Not RAM, disk, heat or the mobile data.

**Fix in place:** the older firmware (`20261019-1`, driver loads version 0.27.129.4 instead of 0.27.138.1) and a pin in
`/etc/pacman.conf` so updates do not bring the bad one back. This is a system file, so `restore.sh` does **not** set it.
After a fresh install, check whether it is still needed first.

```bash
sudo pacman -U /var/cache/pacman/pkg/linux-firmware-realtek-20261019-1-any.pkg.tar.zst   # old package must still be in the cache
sudo sed -i 's/^#IgnorePkg   =.*/IgnorePkg   = linux-firmware-realtek/' /etc/pacman.conf
```

If the old package is gone from the cache, download `linux-firmware-realtek-20261019-1` from the Arch Linux Archive, or install a
newer firmware that people report as working. Then reboot (a driver reload is not enough to be sure).

**Check it works:** after a reboot and a lid close and open, this should print `0`:

```bash
journalctl -b 0 --no-pager -o cat | grep -c 'rtw89.*SER catches'
```

**Stopgap if it loops again:** `sudo modprobe -r rtw89_8852ce && sudo modprobe rtw89_8852ce` (drops Wi-Fi for a few seconds).
Other options people report, not tested here: the `rtw89_core` / `rtw89_pci` module parameters `disable_ps_mode`,
`disable_aspm_l1` and `disable_aspm_l1ss`, with NetworkManager `wifi.powersave = 2`. One user lost the card until a full power
cycle with `disable_ps_mode`, so try the rollback first.

**Remove the pin later:** delete the `IgnorePkg` line when a newer `linux-firmware-realtek` is reported fixed, update, and
re-run the check above. Tested after the rollback on Dec 24: two lid close and open cycles, 0 firmware errors.
The phone-hotspot case and long sleeps were not tested.

## Safety

- Every system file it edits is copied to `<file>.bak-<date>` first. Replaced app settings keep `<file>.bak-<date>` too.
- A real folder in the way of a symlink is moved to `<name>.bak-<date>`, never deleted.
- It is safe to run again. Anything already done is skipped.
- A log is written to `~/restore.log`.
- Unattended mode installs AUR packages without showing you the build script. Use `--ask` if you want to review them.
- `.gitconfig` (your name and email) is one of the saved settings. Remove it from `TRACKED_HOME` in `restore.sh`
  if the repo is public and you do not want it there.

## Files

```
restore.sh        the script
packages.txt      every package, one per line ("aur:" = AUR). Heavy apps are commented out
configs/          saved app settings (dotconfig/ -> ~/.config, home/ -> ~)
```
