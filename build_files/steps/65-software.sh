#!/usr/bin/env bash
# Software in the image beyond Omarchy, for this edition:
# build_files/generated/<edition>/software.txt, generated from apps/apps.tsv.
set -xeuo pipefail

# shellcheck disable=SC1091
source /ctx/build_files/lib.sh

mapfile -t software < <(pkglist "/ctx/build_files/generated/${EDITION}/software.txt")
test "${#software[@]}" -gt 5
pacman -S --needed --noconfirm "${software[@]}"
for p in "${software[@]}"; do pacman -Q "${p}"; done
pacman -S --clean --noconfirm

# Exactly one kernel stays (80-initramfs checks again).
test "$(pacman -Qq | grep -cxE 'linux(-lts|-zen|-hardened)?')" = 1

has() { pacman -Q "$1" >/dev/null 2>&1; }

# Wheel users join the groups the image's tools expect at boot
# (starhaven-groups.service), also users that arrive via bootc switch.
systemctl enable starhaven-groups.service

# libvirt: socket-activated.
if has libvirt; then
    systemctl enable libvirtd.socket
    getent group libvirt
fi
if has tailscale; then
    systemctl enable tailscaled.service
fi

# Rootless containers (Distrobox, Podman) need newuidmap/newgidmap to be privileged.
# Arch gives them file capabilities; those are extended attributes and do not
# survive every way an image is stored or booted, so they are setuid as well
# (as on Debian and Ubuntu).
getcap /usr/bin/newuidmap /usr/bin/newgidmap || true
chmod u+s /usr/bin/newuidmap /usr/bin/newgidmap
stat -c '%A %n' /usr/bin/newuidmap /usr/bin/newgidmap
test -u /usr/bin/newuidmap

# Podman answers `docker` (podman-docker); no reminder on every call.
if has podman-docker; then
    install -d /etc/containers
    touch /etc/containers/nodocker
    docker --version
fi
