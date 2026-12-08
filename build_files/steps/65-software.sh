#!/usr/bin/env bash
# Stage 5: software in the image beyond Omarchy (packages/starhaven-software.txt).
set -xeuo pipefail

# shellcheck disable=SC1091
source /ctx/build_files/lib.sh

mapfile -t software < <(pkglist /ctx/build_files/packages/starhaven-software.txt)
pacman -S --needed --noconfirm "${software[@]}"
for p in "${software[@]}"; do pacman -Q "${p}"; done

# Exactly one kernel stays (80-initramfs checks again).
test "$(pacman -Qq | grep -cxE 'linux(-lts|-zen|-hardened)?')" = 1

# libvirt: socket-activated; wheel users join the libvirt (and gamemode) groups
# at boot (starhaven-groups.service), also users that arrive via bootc switch.
systemctl enable libvirtd.socket starhaven-groups.service
getent group libvirt
getent group gamemode || echo "note: no gamemode group"

systemctl enable tailscaled.service

# Steam comes from the image now, not Flathub.
if grep -q '^steam	' /usr/share/starhaven/routes.tsv; then exit 1; fi

pacman -Q > /usr/share/starhaven/packages.txt
wc -l /usr/share/starhaven/packages.txt
