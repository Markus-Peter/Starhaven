# Starhaven: notes for Claude Code

Starhaven is an immutable bootc image: Arch Linux with the Omarchy (Hyprland) desktop.
Image: `ghcr.io/markus-peter/starhaven`. The README has the stages and how to test.

Two Claude sessions work on this repo:

- **The cloud chat** (Claude project "Linux immutable"). It plans the stages with the
  owner, merges into `main`, watches the builds and keeps the project documents. It
  cannot reach the VM.
- **You, in the test VM.** You can see the running system: logs, units, the real
  files. That is what the cloud chat lacks.

## Rules

1. **Never push to `main`.** A push to `main` starts a 30-minute build and cancels a
   running one. Work on a branch and push the branch. The owner and the cloud chat
   decide on the merge.
2. **One topic per branch**, with a commit message that says what was wrong in the
   running system and how you saw it (the log line, the unit).
3. **The system is read-only. Fix things in the repo, not on the machine.** No
   `pacman`, no AUR helper, no `bootc usr-overlay` left behind. Trying a change on the
   machine to confirm a fix is fine if you say so in the commit message.
4. **Apps:** `apps/apps.tsv` is the only source. After a change run
   `python3 tools/apps.py generate`, commit the generated files, and run
   `python3 tools/apps.py check`.
5. **Nothing whose licence forbids redistribution goes into the image**
   (`build_files/packages/not-redistributable.txt`): VS Code (Microsoft), Claude
   Desktop, Google Chrome, 1Password, Spotify and so on. They are installed from the
   menu into the home folder. 1Password stays out of every build.
6. **Build steps run under `set -euo pipefail`.** No `| head` (SIGPIPE fails the
   build); use `sed -n`. A check that must hold should fail the build, as the
   existing steps do.
7. **Do not ship a file in `system_files/` that a package also owns**: pacman stops
   with "exists in filesystem". Write such files in a build step.
8. A change to `*.md` files alone does not start a build.
9. The VM holds GitHub and Claude logins. Do not copy tokens anywhere.

## Variants

Variants: `mini`, `dx`, `tuxedo-dx`. Each has the channels dev, testing and stable
(tags `mini-dev`, `mini-testing`, `mini-stable`; `starhaven-channel` on the machine).
Builds only move dev; testing and stable are moved by hand with the Promote workflow.
Never move a channel tag from the VM. `tuxedo-dx` adds TUXEDO's
drivers and Control Center (`build_files/hardware/tuxedo.sh`, step `66-hardware.sh`,
build argument `HARDWARE`). In a VM the TUXEDO part can only be checked for presence:
the drivers load on TUXEDO hardware only.

## How to report back

Put what you found in `notes/vm-report.md` on your branch: what you checked, the
command, the result. Short. The cloud chat reads the branches. Things you could not
test from inside the VM belong there too, marked as untested.

## Message from the cloud chat, 2026-12-09

Your branches `first-boot-setup` and `log-fixes` are merged into `main` (build 13).
Both looked right. Thank you for the clear commit messages.

Checked before the merge: both merge cleanly, shell syntax, `tools/apps.py check`,
`kmscon` is in the image, the four tmpfiles lines match upstream systemd, the CI boot
test still gets its test user.

Not tested by anyone yet. Please check after `sudo bootc upgrade` and a reboot into
build 13 (`bootc status` shows the image; `cat /usr/share/starhaven/build` if present):

1. **Did this VM keep its account?** The old image had `starhaven` in `/etc/passwd`,
   the new one does not. If `/etc/passwd` was never changed on this machine, the
   update may have taken the image's version and the entry is gone. Report which
   happened, and whether `/etc/passwd`, `/etc/shadow`, `/etc/group` and `/etc/subuid`
   still agree with each other.
2. `systemctl --failed` and `systemctl --user --failed`: empty?
3. `starhaven-first-boot`, `starhaven-user-setup`, `omarchy-provision-owner`: state and
   journal. On a machine that has a user, the first one should exit at once and the
   Omarchy unit should be skipped by its condition.
4. Are the tmpfiles errors for `/home`, `/srv`, `/root` and `/` gone from
   `journalctl -b -p warning`? Is the `clevis-luks-udisks2` error gone?
5. `bootctl list`: two entries, menu timeout 5 seconds
   (`bootctl status | grep -i timeout`).
6. Anything else in `journalctl -b -p err` that comes from Starhaven's own units or
   from Omarchy scripts.

The owner tests by hand: the X boot splash, the boot menu, the first-boot setup on a
fresh VM, and the menu entries Install > AI > Claude, Install > Editor > VSCodium and
VS Code (Microsoft), Install > AUR. If he asks you to look at one of those, the
logs of the installers are the useful part
(`~/.local/state/starhaven/`, `journalctl --user -b`).

Open decisions that are the owner's, not ours: Nautilus, llama.cpp, Emacs, the
Windows VM menu entry (it uses Docker), kitty in the mini edition, nicer titles for
the boot entries.
