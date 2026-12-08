#!/usr/bin/env bash
# Runs in a throw-away Arch container (the "tool"). Builds /newroot: an empty
# root filled with `base` from Omarchy's stable channel. Nothing of the tool
# image itself ends up in Starhaven.
set -xeuo pipefail

# shellcheck disable=SC1091
source /ctx/build_files/versions.env

# pacman.conf for Starhaven: the tool's options, our repositories.
conf=/tmp/starhaven-pacman.conf
awk '/^\[(core|extra|multilib|omarchy|core-testing|extra-testing|multilib-testing)\]$/ {skip=1; next}
     /^\[[^]]+\]$/ {skip=0}
     !skip {print}' /etc/pacman.conf > "${conf}"
# The container image drops docs and locales (NoExtract); an OS needs them.
sed -i '/^[[:space:]]*NoExtract[[:space:]]*=/d' "${conf}"
printf '\n' >> "${conf}"
cat /ctx/build_files/pacman/repos.conf >> "${conf}"

# Trust Omarchy's packages: its keyring package is pinned by checksum.
curl -fsSL --retry 3 "https://pkgs.omarchy.org/stable/x86_64/${OMARCHY_KEYRING_PKG}" -o "/tmp/${OMARCHY_KEYRING_PKG}"
echo "${OMARCHY_KEYRING_SHA256}  /tmp/${OMARCHY_KEYRING_PKG}" | sha256sum -c -
pacman-key --init
pacman-key --populate archlinux
pacman -U --noconfirm --disable-sandbox "/tmp/${OMARCHY_KEYRING_PKG}"
pacman-key --populate omarchy

# Package hooks expect a booted system or a prepared chroot; switch them off for
# the bootstrap. The next build stages run with hooks on.
mkdir -p /newroot/var/lib/pacman /newroot/var/log /tmp/cache /tmp/no-hooks
cp "${conf}" /tmp/bootstrap.conf
for hook in /usr/share/libalpm/hooks/*.hook; do
    ln -s /dev/null "/tmp/no-hooks/$(basename "${hook}")"
done
sed -i '/^\[options\]$/a HookDir = /tmp/no-hooks' /tmp/bootstrap.conf

pacman --config /tmp/bootstrap.conf --root /newroot --dbpath /newroot/var/lib/pacman \
    --cachedir /tmp/cache --gpgdir /etc/pacman.d/gnupg --logfile /newroot/var/log/pacman.log \
    --disable-sandbox --noconfirm -Sy base omarchy-keyring

install -m 0644 "${conf}" /newroot/etc/pacman.conf
# No keyring in the image (see pacman-keys.sh).
rm -rf /newroot/etc/pacman.d/gnupg
