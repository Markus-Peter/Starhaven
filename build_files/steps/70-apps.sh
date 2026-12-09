#!/usr/bin/env bash
# Apps: the Install/Remove menu for this edition, apps in the home folder,
# containers. Source of truth: apps/apps.tsv.
set -xeuo pipefail

# shellcheck disable=SC1091
source /ctx/build_files/lib.sh

# --- nothing in the image that may not be redistributed ------------------------
mapfile -t forbidden < <(pkglist /ctx/build_files/packages/not-redistributable.txt)
for package in "${forbidden[@]}"; do
    if pacman -Q "${package}" 2>/dev/null; then
        echo "FAIL: ${package} is in the image (build_files/packages/not-redistributable.txt)" >&2
        exit 1
    fi
done

# --- commands of this stage ---------------------------------------------------------
for command in starhaven-home-app starhaven-aur starhaven-brew-setup; do
    test -x "/usr/bin/${command}"
done
for tool in curl jq gpg gpgv bsdtar sha256sum flock git distrobox podman gum update-desktop-database; do
    command -v "${tool}"
done

# --- menu ---------------------------------------------------------------------------
# Labels and new entries (menu-patch.json), entries this edition hides
# (generated menu.json), and everything whose packages are already in the image.
menu=$(find /usr/share/omarchy -name omarchy-menu.jsonc -path '*default/omarchy/*' | head -1)
test -n "${menu}"
pacman -Qq > /tmp/installed.txt
python3 /ctx/build_files/menu-patch.py "${menu}" --installed /tmp/installed.txt \
    /ctx/build_files/menu-patch.json "/ctx/build_files/generated/${EDITION}/menu.json"
grep -c '"when":"false"' "${menu}"
grep -q '"install.editor.vscodium"' "${menu}"

# --- apps in the home folder stay current ----------------------------------------
systemctl --global enable starhaven-home-apps.timer

# --- containers -------------------------------------------------------------------
# `docker` and Docker-API clients reach rootless Podman through its user socket.
systemctl --global enable podman.socket

# Report only: the database Quadlets convert to services.
(
    set +e
    fake=/tmp/quadlet-test
    mkdir -p "${fake}/bin" "${fake}/home"
    printf '#!/bin/sh\nexit 0\n' > "${fake}/bin/systemctl"
    chmod +x "${fake}/bin/systemctl"
    HOME="${fake}/home" PATH="${fake}/bin:${PATH}" omarchy-install-docker-dbs Redis PostgreSQL
    cat "${fake}/home/.config/containers/systemd/redis.container"
    QUADLET_UNIT_DIRS="${fake}/home/.config/containers/systemd" /usr/lib/podman/quadlet -dryrun -user 2>&1 | grep -E 'ExecStart|quadlet|rror' | head -20
    echo "quadlet dry run: $?"
) || true

# --- record ---------------------------------------------------------------------------
pacman -Q > /usr/share/starhaven/packages.txt
wc -l /usr/share/starhaven/packages.txt
cat /usr/share/starhaven/edition
