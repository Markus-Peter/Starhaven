#!/usr/bin/env bash
# Generic (not host-only) initramfs with the bootc dracut module (from bootcrew/mono).
set -xeuo pipefail

mkdir -p /usr/lib/dracut/dracut.conf.d/
printf "systemdsystemconfdir=/etc/systemd/system\nsystemdsystemunitdir=/usr/lib/systemd/system\n" \
    > /usr/lib/dracut/dracut.conf.d/30-starhaven-fix-bootc-module.conf
printf 'reproducible=yes\nhostonly=no\ncompress=zstd\nadd_dracutmodules+=" bootc "\n' \
    > /usr/lib/dracut/dracut.conf.d/30-starhaven-bootc-container-build.conf

# No boot splash in the initramfs for now: Omarchy's splash is built for
# mkinitcpio, and plain plymouth is one more thing between power-on and login.
printf 'omit_dracutmodules+=" plymouth "\n' \
    > /usr/lib/dracut/dracut.conf.d/31-starhaven-no-plymouth.conf

# The image has exactly one kernel.
mapfile -t kernels < <(find /usr/lib/modules -mindepth 2 -maxdepth 2 -name vmlinuz -printf '%h\n')
test "${#kernels[@]}" -eq 1
kver="$(basename "${kernels[0]}")"
dracut --force --kver "${kver}" "/usr/lib/modules/${kver}/initramfs.img"
