#!/usr/bin/env bash
# Final bootc filesystem layout (from bootcrew/mono): /var is empty in the image,
# the usual writable dirs are symlinks into /var, composefs is enabled.
# Runs last, in its own RUN (see Containerfile).
set -xeuo pipefail

rm -rf /boot /home /root /usr/local /srv /opt /mnt /var \
       /usr/lib/sysimage/log /usr/lib/sysimage/cache/pacman/pkg

mkdir -p /sysroot /boot /usr/lib/ostree /var

# /run is runtime-only; drop what package hooks left there (mounts may refuse, that's fine).
find /run -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null || true

ln -sT sysroot/ostree /ostree
ln -sT var/roothome /root
ln -sT var/srv /srv
ln -sT var/opt /opt
ln -sT var/mnt /mnt
ln -sT var/home /home
ln -sT ../var/usrlocal /usr/local

{
    for dir in opt home srv mnt usrlocal; do echo "d /var/$dir 0755 root root -"; done
    echo "d /var/roothome 0700 root root -"
    echo "d /run/media 0755 root root -"
} > /usr/lib/tmpfiles.d/bootc-base-dirs.conf

printf '[composefs]\nenabled = yes\n[sysroot]\nreadonly = true\n' > /usr/lib/ostree/prepare-root.conf
