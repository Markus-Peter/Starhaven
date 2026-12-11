# Starhaven

An immutable Arch Linux image (bootc) with the Omarchy desktop (Hyprland).
Sibling of the Fedora Atomic KDE image Gladsheim.

> **Prototype, stage 5b.** The image contains no user: the first boot asks for the
> language, the keyboard and your account (SSH is key-only). Do not install on real
> hardware yet.

## Stages

| Stage | Goal | Status |
|---|---|---|
| 1 | Minimal Arch bootc image boots in a VM; `bootc upgrade` / `rollback` work | done |
| 2 | CI publishes to GHCR (rechunked), `bootc switch` from the registry | done |
| 3 | Plain Hyprland, login, PipeWire, NetworkManager | done |
| 4 | Omarchy (pinned) as the desktop, one Omarchy theme, Flathub | done |
| 4b | Omarchy's update/package commands made image-aware, Bazaar, firewall (ufw + gufw), placeholder branding | done |
| 4c | Signed images (cosign), background updates | done |
| 5a | Software in the image (Steam, developer tools, virtual machines) | done |
| 5b | One app table with editions; apps from the vendor into the home folder, Homebrew, Arch container, Podman | in progress |
| 5c | Hardware spins: TUXEDO (drivers, Control Center), ROG | TUXEDO DX built, not yet tried on the laptop; ROG - |
| 5d | More GPU memory for local AI on integrated AMD GPUs, DX and up (`starhaven-gpu-memory`, [doc](system_files/usr/share/doc/starhaven/gpu-memory.md)) | built, not yet tried on the laptop |
| 6 | Installer ISO; first-boot user setup instead of the test user | first-boot setup done |

## Variants and release channels

Three variants of the image, all in `ghcr.io/markus-peter/starhaven`:

| Variant | What |
|---|---|
| `mini` | Mini edition for any hardware: the desktop, browser, terminals, firewall, containers, codecs. Everything else installs from the menu (Claude Desktop, Claude Code, editors, Steam as Flatpak …). |
| `dx` | DX edition for any hardware |
| `tuxedo-dx` | DX plus TUXEDO's kernel drivers (built for the image's kernel) and the TUXEDO Control Center. Not yet tried on a TUXEDO laptop. |

Each variant has three channels. A machine follows one of them; `starhaven-channel`
(or Update > Channel in the menu) shows and changes it.

| Tag | Gets | For |
|---|---|---|
| `<variant>-dev` | every build that passed the automatic tests (boot test, disk image, installer ISO) | quick tests |
| `<variant>-testing` | a dev build picked by hand | testing on real hardware |
| `<variant>-stable` | a testing build after about a week without problems | everyone else |

- **Versions are build dates (YY.MM.DD):** `26.12.11`, then `26.12.11.1` for a second
  build that day. The system calls itself `Starhaven Mini 26.12.11 alpha - Om 4.6.0`
  (boot menu, `/etc/os-release`): date, milestone word (`build_files/versions.env`,
  until 1.0) and the Omarchy version the image was built with.
- **Permanent tags of every build:** `<variant>-26.12.11` and the commit
  (`<sha>-<variant>`; for dx just `<sha>`).
- **Promotion is retagging, not rebuilding:** Actions → "Promote a build to a channel"
  (`.github/workflows/promote.yml`, `tools/promote.sh`). The build keeps its digest and
  its signature. stable only takes a build that was in testing. testing and stable
  also leave a permanent tag (`mini-testing-26.12.11`).
- **Old tags** (`mini`, `dx`, `tuxedo-dx`, `latest`) are no longer moved by builds.
  From the first promotion to stable they follow `<variant>-stable` (`latest` follows dx).
- **Daily run (03:53 UTC):** builds only if `main` has a commit that was never built,
  e.g. one pushed with `[skip ci]`.

Pinned inputs and checksums: `build_files/versions.env`.

## How it is built

| Path | What |
|---|---|
| `Containerfile` | stages: bootstrap → stable-base → bootc-builder → system |
| `build_files/versions.env` | pinned inputs (bootc, Omarchy, keyring, Flathub file) |
| `build_files/pacman/repos.conf` | package sources: Omarchy's stable channel |
| `build_files/packages/base.txt` | the minimal bootable system |
| `build_files/packages/omarchy-excluded.txt` | what of Omarchy's own package list is left out |
| `build_files/packages/starhaven-extra.txt` | system plumbing added on top |
| `apps/apps.tsv` | **the app table**: where every app comes from, per edition (`apps/README.md` is its readable form) |
| `tools/apps.py` | generates `build_files/generated/<edition>/` (image packages, install routes, menu) from the table |
| `build_files/packages/not-redistributable.txt` | packages that must never be in the image (licence); the build fails on them |
| `build_files/steps/NN-*.sh` | build steps, run in order |
| `build_files/bootc-rootfs.sh` | final bootc filesystem layout (runs last) |
| `system_files/` | static files copied into the image |
| `.github/workflows/build.yml` | build, rechunk, push, VM boot test, qcow2 artifact |

- **Packages** come from Omarchy's stable channel: its `[omarchy]` repository first, then
  Arch's core/extra/multilib from Omarchy's frozen mirror. That mirror only moves when
  Omarchy releases, which pins the Arch package set. The `omarchy` and `omarchy-settings`
  packages themselves are pinned by version and SHA-256.
- **bootc** is built from source (no SELinux on Arch); construction after
  [bootcrew/mono](https://github.com/bootcrew/mono). Boot loader: systemd-boot, UEFI only,
  unsigned for now.
- **bootc owns the boot chain.** Omarchy's boot integration (Limine, snapshots, boot image
  builds) is not active: its boot backend reports `none`.
- **No pacman keyring in the image**; it only exists during the build.
- **Themes:** only Tokyo Night of Omarchy's themes is kept.
- **Flatpak:** Flathub is the system-wide source (`/etc/flatpak/remotes.d`).

- **Omarchy on a read-only system:** its package and update commands are replaced
  (`system_files/usr/lib/starhaven/omarchy`, originals kept in `/usr/lib/starhaven/omarchy-original`).
  Update = `bootc upgrade` + `flatpak update` + apps in the home folder, Homebrew and the Arch container.
  Install > Package opens **Bazaar** (Flathub, installed at first boot). Menu changes: `build_files/menu-patch.json`.
- **Apps: one source per app** (`apps/apps.tsv`), in this order: the image only when the app
  needs the system or works badly in a sandbox; otherwise Flatpak; command-line tools from
  Homebrew (`starhaven-brew-setup`) or the vendor's installer; apps that exist only as Arch
  packages in an Arch container (`starhaven-aur`, Distrobox). Menu entries of apps that are
  already in the image are hidden. Editions: mini < dx < gamer (build argument `EDITION`, default dx).
- **Not shipped for licence reasons**, installed from the menu into the home folder and kept
  current (`starhaven-home-app`): Microsoft VS Code, Claude Desktop (Anthropic's signed
  repository; unsupported outside Debian/Ubuntu), and VSCodium. Google Chrome: Flatpak.
- **Docker:** none. `docker` is Podman (`podman-docker`, user socket); Install > Development >
  Database runs databases as Podman Quadlets (systemd user services).
- **Boot:** systemd-boot shows its menu for 5 seconds with the current image and the one
  before it (rollback): `loader.conf` in the image for new installations, an EFI variable set
  once for existing ones. Boot splash: Plymouth, theme `starhaven-placeholder` (a big X until
  the real logo exists; `tools/branding.py`, `build_files/steps/75-boot.sh`), kernel arguments
  `quiet splash` (`/usr/lib/bootc/kargs.d`).
- **Firewall:** ufw on (incoming closed), GUI: gufw.
- **Branding:** placeholder Starhaven wordmark and star (`tools/branding.py` → `build_files/branding`)
  on the login screen, bar, About, screensaver and shutdown icon. Omarchy-branded wallpapers removed.

## Install from the ISO

Every build makes an installer ISO per variant and installs it once in a VM before it
is offered: Actions → Build Starhaven → run → Artifacts → `starhaven-<variant>-dev.iso`
(about 6 GB, the ISO file itself, nothing to unpack). That ISO installs the build it
came from and then follows the dev channel. ISOs that follow testing or stable come
from the Promote workflow (`starhaven-<variant>-stable.iso`, kept 90 days).

- **UEFI only, Secure Boot off.** Nothing on the ISO is signed yet.
- Boot it from a USB stick (`sudo dd if=starhaven-mini-dev.iso of=/dev/sdX bs=4M status=progress`)
  or as a VM's CD (`just vm-iso`).
- The installer asks for the disk and deletes it completely: no dual boot, no disk
  encryption yet. It needs no network; the system image is on the ISO.
- After the restart the first-boot setup asks for language, keyboard and your account.
- The installed system updates itself from the ISO's channel, `ghcr.io/markus-peter/starhaven:<variant>-<channel>`.

How it is made: `iso/build-iso.sh` (the live system is the image itself plus
`iso/Containerfile.live`; the installer is `iso/live/usr/lib/starhaven/installer/starhaven-install`
and runs `bootc install to-disk` from the image stored on the ISO). Test: `iso/test/test-iso.sh`.

## Test in a VM

1. Either update an existing Starhaven VM: `sudo bootc upgrade && sudo systemctl reboot`
   (from a text console: Ctrl+Alt+F2), or download the `starhaven-<variant>-qcow2` artifact
   from the latest run (Actions → Build Starhaven → run → Artifacts), unzip it and:
   ```bash
   sudo cp path/to/starhaven.qcow2 /var/lib/libvirt/images/
   just vm /var/lib/libvirt/images/starhaven.qcow2
   ```
2. VM settings in virt-manager:
   - **Firmware: UEFI without Secure Boot** (`just vm` does that; systemd-boot is unsigned).
   - **3D on** for Hyprland: Display Spice with Listen type *None* and OpenGL, Video *Virtio*
     with 3D acceleration.
3. A new VM starts with Omarchy's first-boot setup: pick the language, the keyboard and
   your account (user name and password; the password also becomes root's).
   An updated VM keeps its account. One from before the first-boot setup still has the
   old test password `starhaven`: change it with `passwd`. Should the update lose
   the account, the first-boot setup appears and makes a new one (the same user name
   keeps its home folder).
4. Roll back if needed: `sudo bootc rollback && sudo systemctl reboot`.

## Credits

- Arch Linux.
- [Omarchy](https://omarchy.org) by David Heinemeier Hansson, MIT licence.
- bootc construction adapted from bootcrew/mono (Apache-2.0); the Omarchy-on-bootc
  approach was informed by joshyorko/omarchy-bootc.
