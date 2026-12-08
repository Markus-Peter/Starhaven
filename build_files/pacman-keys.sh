#!/usr/bin/env bash
# Make a pacman keyring for this build step only. The keyring directory must be
# a tmpfs mount (see Containerfile), so no private master key is ever written
# into an image layer - otherwise every installed machine would share it.
set -euo pipefail

if [[ "$(findmnt -T /etc/pacman.d/gnupg -no FSTYPE)" != tmpfs ]]; then
    echo "pacman-keys: /etc/pacman.d/gnupg must be a tmpfs mount during the build" >&2
    exit 1
fi
pacman-key --init
pacman-key --populate archlinux omarchy
