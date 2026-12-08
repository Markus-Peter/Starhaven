#!/usr/bin/env bash
# Minimal system: kernel, firmware, bootc runtime needs, console tools.
# Stage 1 on purpose: no desktop, no extra software.
set -xeuo pipefail

PACKAGES=(
    # base system + kernel
    base linux linux-firmware amd-ucode intel-ucode
    # bootc / ostree runtime (bubblewrap: bootc install sandboxes bootupctl)
    bubblewrap dracut ostree skopeo podman
    # filesystems bootc install may create
    btrfs-progs e2fsprogs xfsprogs dosfstools
    # dbus / glib needed by ostree tooling
    dbus dbus-glib glib2
    # users, login, admin
    shadow sudo openssh
    # small console comforts for testing
    nano less which
)

pacman -S --noconfirm --needed "${PACKAGES[@]}"
pacman -S --clean --noconfirm
