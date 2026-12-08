#!/usr/bin/env bash
# pacman setup for an image build.
set -xeuo pipefail

bash /ctx/build_files/pacman-keys.sh

# pacman keeps its database and cache under /var, which a bootc image does not
# ship. Move them to /usr/lib/sysimage (from bootcrew/mono).
mkdir -p /var/lib/pacman /var/cache/pacman/pkg /var/log
touch /var/log/pacman.log
grep "= */var" /etc/pacman.conf \
    | sed "/= *\/var/s/.*=// ; s/ //" \
    | xargs -n1 sh -c 'mkdir -p "/usr/lib/sysimage/$(dirname $(echo $1 | sed "s@/var/@@"))" && mv -v "$1" "/usr/lib/sysimage/$(echo "$1" | sed "s@/var/@@")"' ''
sed -i -e "/= *\/var/ s/^#//" \
       -e "s@= */var@= /usr/lib/sysimage@g" \
       -e "/DownloadUser/d" /etc/pacman.conf

# bootc owns kernel, initramfs and boot loader. Switch off the package hooks
# that would build boot images or write to /boot: a same-named hook in a later
# HookDir wins, and a link to /dev/null disables it (alpm-hooks(5)).
install -d /etc/pacman.d/hooks /usr/share/starhaven/pacman-hooks
for hook in 60-mkinitcpio-remove.hook 90-mkinitcpio-install.hook \
            60-dracut-remove.hook 90-dracut-install.hook; do
    ln -sfn /dev/null "/usr/share/starhaven/pacman-hooks/${hook}"
done
sed -i '0,/^\[options\]$/s||[options]\nHookDir = /etc/pacman.d/hooks\nHookDir = /usr/share/starhaven/pacman-hooks|' /etc/pacman.conf
pacman-conf HookDir
pacman-conf HookDir | grep -q 'starhaven/pacman-hooks'

pacman -Syu --noconfirm

# The bootstrap root was copied between build stages; reinstall the base packages
# whose programs carry file capabilities, in case the copy dropped them.
pacman -S --noconfirm shadow iputils
