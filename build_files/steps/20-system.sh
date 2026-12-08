#!/usr/bin/env bash
# Services, locale, keyboard, identity. Static files come from system_files/.
set -xeuo pipefail

cp -a /ctx/system_files/. /

# Network (systemd-networkd for now; NetworkManager comes with the desktop stage).
systemctl enable systemd-networkd systemd-resolved systemd-timesyncd sshd
systemctl mask systemd-firstboot.service

# machine-id is generated on first boot; localtime must exist.
echo "uninitialized" > /etc/machine-id
ln -sf /usr/share/zoneinfo/Europe/Vienna /etc/localtime

# Locale: English UI with Austrian formats; German keyboard on the console.
sed -i -e 's/^#\(en_US.UTF-8 UTF-8\)/\1/' -e 's/^#\(de_AT.UTF-8 UTF-8\)/\1/' /etc/locale.gen
locale-gen
# locale-gen only prints an error for missing definitions; fail the build instead.
locale -a | grep -qx 'de_AT.utf8'
locale -a | grep -qx 'en_US.utf8'

# Default hostname. /etc/hostname is bind-mounted during podman build (writes are lost),
# so set systemd's fallback via os-release instead; an installer may still write /etc/hostname.

# Home directories live in /var/home on bootc systems.
sed -i 's|^HOME=.*|HOME=/var/home|' /etc/default/useradd

# wheel may use sudo.
install -d -m 0750 /etc/sudoers.d
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/10-wheel
chmod 0440 /etc/sudoers.d/10-wheel

# Name the system in os-release. NAME/ID stay "Arch Linux"/"arch" so tools keep working.
# /etc/os-release may be its own file on Arch; make it the usual link to /usr/lib/os-release.
sed -i --follow-symlinks 's/^PRETTY_NAME=.*/PRETTY_NAME="Starhaven (prototype, based on Arch Linux)"/' /usr/lib/os-release
grep -q '^DEFAULT_HOSTNAME=' /usr/lib/os-release || echo 'DEFAULT_HOSTNAME=starhaven' >> /usr/lib/os-release
ln -sfn ../usr/lib/os-release /etc/os-release
grep -q '^PRETTY_NAME="Starhaven' /etc/os-release
