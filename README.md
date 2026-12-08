# Starhaven

An immutable Arch Linux image (bootc) with the Omarchy desktop (Hyprland).
Sibling of the Fedora Atomic KDE image Gladsheim.

> **Prototype, stage 4b.** Contains a test user `starhaven` / `starhaven`
> (SSH is key-only). Do not install on real hardware yet.

## Stages

| Stage | Goal | Status |
|---|---|---|
| 1 | Minimal Arch bootc image boots in a VM; `bootc upgrade` / `rollback` work | done |
| 2 | CI publishes to GHCR (rechunked), `bootc switch` from the registry | done |
| 3 | Plain Hyprland, login, PipeWire, NetworkManager | done |
| 4 | Omarchy (pinned) as the desktop, one Omarchy theme, Flathub | done |
| 4b | Omarchy's update/package commands made image-aware, Bazaar, firewall (ufw + gufw), placeholder branding | in progress |
| 5 | Software lists per spin, TUXEDO drivers | - |
| 6 | Installer ISO, first-boot user setup instead of the test user | - |

## How it is built

| Path | What |
|---|---|
| `Containerfile` | stages: bootstrap → stable-base → bootc-builder → system |
| `build_files/versions.env` | pinned inputs (bootc, Omarchy, keyring, Flathub file) |
| `build_files/pacman/repos.conf` | package sources: Omarchy's stable channel |
| `build_files/packages/base.txt` | the minimal bootable system |
| `build_files/packages/omarchy-excluded.txt` | what of Omarchy's own package list is left out |
| `build_files/packages/starhaven-extra.txt` | what is added on top |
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
  Update = `bootc upgrade` + `flatpak update`. Install > Package opens **Bazaar** (Flathub,
  installed at first boot). Other installs follow `/usr/share/starhaven/routes.tsv`:
  Flathub, the official installer into the home folder, or Nerd Fonts into the home folder;
  anything else gets a notice instead of a pacman error. Menu changes: `build_files/menu-patch.json`.
- **Firewall:** ufw on (incoming closed), GUI: gufw.
- **Branding:** placeholder Starhaven wordmark and star (`tools/branding.py` → `build_files/branding`)
  on the login screen, bar, About, screensaver and shutdown icon. Omarchy-branded wallpapers removed.

## Test in a VM

1. Either update an existing Starhaven VM: `sudo bootc upgrade && sudo systemctl reboot`
   (from a text console: Ctrl+Alt+F2), or download the `starhaven-qcow2-<sha>` artifact
   from the latest run (Actions → Build Starhaven → run → Artifacts), unzip it and:
   ```bash
   sudo cp path/to/starhaven.qcow2 /var/lib/libvirt/images/
   just vm /var/lib/libvirt/images/starhaven.qcow2
   ```
2. VM settings in virt-manager:
   - **Firmware: UEFI without Secure Boot** (`just vm` does that; systemd-boot is unsigned).
   - **3D on** for Hyprland: Display Spice with Listen type *None* and OpenGL, Video *Virtio*
     with 3D acceleration.
3. Log in as `starhaven` / `starhaven`.
4. Roll back if needed: `sudo bootc rollback && sudo systemctl reboot`.

## Credits

- Arch Linux.
- [Omarchy](https://omarchy.org) by David Heinemeier Hansson, MIT licence.
- bootc construction adapted from bootcrew/mono (Apache-2.0); the Omarchy-on-bootc
  approach was informed by joshyorko/omarchy-bootc.
