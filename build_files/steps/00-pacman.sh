#!/usr/bin/env bash
# pacman keeps its database and cache under /var, which bootc does not ship.
# Move them to /usr/lib/sysimage (from bootcrew/mono), then update the base.
set -xeuo pipefail

grep "= */var" /etc/pacman.conf \
    | sed "/= *\/var/s/.*=// ; s/ //" \
    | xargs -n1 sh -c 'mkdir -p "/usr/lib/sysimage/$(dirname $(echo $1 | sed "s@/var/@@"))" && mv -v "$1" "/usr/lib/sysimage/$(echo "$1" | sed "s@/var/@@")"' ''

sed -i -e "/= *\/var/ s/^#//" \
       -e "s@= */var@= /usr/lib/sysimage@g" \
       -e "/DownloadUser/d" /etc/pacman.conf

# The Arch container image strips locales, man pages etc. (NoExtract). A full OS needs them.
sed -i '/^[[:space:]]*NoExtract[[:space:]]*=/d' /etc/pacman.conf

pacman -Syu --noconfirm
# Restore the locale definitions that NoExtract removed from glibc.
pacman -S --noconfirm glibc
