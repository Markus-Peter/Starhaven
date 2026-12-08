#!/usr/bin/env bash
# Stage 3: desktop foundation without Omarchy.
#   Hyprland (via uwsm), greetd + tuigreet login, PipeWire, NetworkManager,
#   portals, polkit agent, fonts, a terminal, VM guest tools.
# Omarchy (stage 4) replaces the greeter and brings its own configs.
set -xeuo pipefail

PACKAGES=(
    # compositor + session management (Omarchy launches Hyprland through uwsm)
    hyprland uwsm xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
    hyprpolkitagent polkit qt6-wayland wl-clipboard
    # login: greetd with a text greeter (Omarchy currently uses greetd too)
    greetd greetd-tuigreet
    # audio
    pipewire pipewire-pulse pipewire-alsa pipewire-jack wireplumber
    # network + bluetooth
    networkmanager bluez bluez-utils
    # graphics (AMD/Intel; NVIDIA comes with the hardware spins)
    mesa vulkan-radeon vulkan-intel
    # terminals: kitty is what Hyprland's generated default config starts, foot is Omarchy's
    kitty foot
    # fonts, user dirs
    noto-fonts noto-fonts-emoji ttf-dejavu xdg-user-dirs xdg-utils
    # VM guest tools (testing in virt-manager)
    qemu-guest-agent spice-vdagent
)

pacman -S --noconfirm --needed "${PACKAGES[@]}"
pacman -S --clean --noconfirm

# NetworkManager replaces systemd-networkd from stage 1 (resolved stays for DNS).
systemctl disable systemd-networkd.service systemd-networkd.socket 2>/dev/null || true  # stage-1 leftover, if any
systemctl enable NetworkManager.service bluetooth.service greetd.service

# Audio for every user session.
systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service

systemctl set-default graphical.target

# Sanity: the session files the greeter offers must exist.
ls /usr/share/wayland-sessions/
test -e /usr/share/wayland-sessions/hyprland.desktop

# New users start Hyprland with a German keyboard: Hyprland copies its example config
# into ~/.config/hypr/hyprland.lua on first start, so ship that same file, set to "de".
# (Omarchy, stage 4, reads XKBLAYOUT from /etc/vconsole.conf instead.)
install -D -m 0644 /usr/share/hypr/hyprland.lua /etc/skel/.config/hypr/hyprland.lua
sed -i -E -e 's/^(\s*kb_layout\s*=\s*)"us"/\1"de"/' \
          -e 's/^(\s*kb_variant\s*=\s*)""/\1"nodeadkeys"/' /etc/skel/.config/hypr/hyprland.lua
grep -qE '^\s*kb_layout\s*=\s*"de"' /etc/skel/.config/hypr/hyprland.lua
grep -qE '^\s*kb_variant\s*=\s*"nodeadkeys"' /etc/skel/.config/hypr/hyprland.lua
