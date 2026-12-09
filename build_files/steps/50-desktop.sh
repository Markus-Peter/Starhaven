#!/usr/bin/env bash
# Desktop services around Omarchy: network, audio, Flathub.
set -xeuo pipefail

# shellcheck disable=SC1091
source /ctx/build_files/versions.env

# NetworkManager owns networking (resolved stays for DNS).
systemctl disable systemd-networkd.service systemd-networkd.socket 2>/dev/null || true
systemctl enable NetworkManager.service bluetooth.service
# Nothing waits for networkd: NetworkManager owns the network, and services that
# need the internet wait for it themselves (flatpak-setup).
systemctl mask systemd-networkd-wait-online.service

# Audio for every user session.
systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service

systemctl set-default graphical.target

# Flathub as the system-wide Flatpak source. Arch's flatpak ships no remote at
# all; a file in /etc/flatpak/remotes.d is picked up by flatpak itself.
install -d /etc/flatpak/remotes.d
curl -fsSL --retry 3 https://dl.flathub.org/repo/flathub.flatpakrepo -o /etc/flatpak/remotes.d/flathub.flatpakrepo
echo "${FLATHUB_REPO_SHA256}  /etc/flatpak/remotes.d/flathub.flatpakrepo" | sha256sum -c -
chmod 0644 /etc/flatpak/remotes.d/flathub.flatpakrepo
