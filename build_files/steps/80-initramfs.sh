#!/usr/bin/env bash
# Generic (not host-only) initramfs with the bootc dracut module (from bootcrew/mono).
set -xeuo pipefail

mkdir -p /usr/lib/dracut/dracut.conf.d/
printf "systemdsystemconfdir=/etc/systemd/system\nsystemdsystemunitdir=/usr/lib/systemd/system\n" \
    > /usr/lib/dracut/dracut.conf.d/30-starhaven-fix-bootc-module.conf
printf 'reproducible=yes\nhostonly=no\ncompress=zstd\nadd_dracutmodules+=" bootc "\n' \
    > /usr/lib/dracut/dracut.conf.d/30-starhaven-bootc-container-build.conf

kver="$(find /usr/lib/modules -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort -V | tail -n 1)"
dracut --force --kver "${kver}" "/usr/lib/modules/${kver}/initramfs.img"
