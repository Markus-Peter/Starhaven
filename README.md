# Starhaven

An immutable Arch Linux image (bootc), heading towards a Hyprland/Omarchy desktop.
Sibling of the Fedora Atomic KDE image Gladsheim.

> **Prototype, stage 3.** Plain Hyprland desktop (no Omarchy yet). Contains a test user
> `starhaven` / `starhaven` (console only, SSH is key-only). Do not install on real hardware.

## Stages

| Stage | Goal | Status |
|---|---|---|
| 1 | Minimal Arch bootc image boots in a VM; `bootc upgrade` / `rollback` work | done |
| 2 | CI publishes to GHCR, `bootc switch` from the registry | done |
| 3 | Hyprland (uwsm), greetd + tuigreet, PipeWire, portals, NetworkManager | in progress |
| 4 | Omarchy (pinned), image-aware update/package commands; only one Omarchy theme kept (Tokyo Night), own themes from `Markus-Peter/themes` | - |
| 5 | Software lists, themes, TUXEDO drivers | - |
| 6 | Installer ISO | - |

Software is added only after the previous stage boots.

## Layout

| Path | What |
|---|---|
| `Containerfile` | bootc build stage + OS image |
| `build_files/versions.env` | pinned inputs |
| `build_files/steps/NN-*.sh` | build steps, run in order |
| `build_files/bootc-rootfs.sh` | final bootc filesystem layout (runs last) |
| `system_files/` | static files copied into the image |
| `.github/workflows/build.yml` | build, push, VM boot test, qcow2 artifact |

Construction follows [bootcrew/mono](https://github.com/bootcrew/mono) (Arch on bootc);
Arch has no SELinux, so bootc is built without it. Bootloader: systemd-boot (UEFI only).

## Test in a VM

1. Download the `starhaven-qcow2-<sha>` artifact from the latest successful run
   (Actions → Build Starhaven → run → Artifacts) and unzip it (it unpacks into a folder).
   Or build locally: `just build && just disk`.
2. Copy the disk where libvirt can read it and create the VM:
   ```bash
   sudo cp path/to/starhaven.qcow2 /var/lib/libvirt/images/
   just vm /var/lib/libvirt/images/starhaven.qcow2
   ```
   Then open `starhaven-proto` in virt-manager.
   - **Secure Boot must be off**: systemd-boot is not signed yet. `virt-install --boot uefi`
     alone picks the Secure Boot firmware on Fedora hosts ("Access Denied").
   - **No 3D/OpenGL**: not needed for a console system; Spice + OpenGL froze the host once.
3. Log in on the console as `starhaven` / `starhaven`.
4. Check:
   ```bash
   cat /etc/os-release | grep PRETTY
   sudo bootc status
   systemctl --failed
   ```
5. Update and roll back (after a newer build is on GHCR):
   ```bash
   sudo bootc switch ghcr.io/markus-peter/starhaven:latest   # once: the disk is installed from a fixed sha
   sudo systemctl reboot
   sudo bootc rollback && sudo systemctl reboot
   ```

## Credits

Arch Linux base. bootc construction adapted from bootcrew/mono (Apache-2.0).
