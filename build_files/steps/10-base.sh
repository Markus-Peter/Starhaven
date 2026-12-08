#!/usr/bin/env bash
# Minimal bootable system: kernel, firmware, bootc runtime needs, console tools.
# The list is build_files/packages/base.txt.
set -xeuo pipefail

# shellcheck disable=SC1091
source /ctx/build_files/lib.sh

mapfile -t packages < <(pkglist /ctx/build_files/packages/base.txt)
pacman -S --noconfirm --needed "${packages[@]}"
