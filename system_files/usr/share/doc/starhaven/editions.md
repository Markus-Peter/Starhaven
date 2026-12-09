# Starhaven editions

The system is one read-only image. Which apps are part of it depends on the
edition; everything else installs from the Install menu without changing the
image (Flatpak, downloads into your home folder, Homebrew, the Arch container).

- mini:  the Omarchy desktop, browser, terminals, firewall, containers (Podman, Distrobox)
- dx:    mini + Steam and gaming tools, developer tools, virtual machines, Tailscale and VPN tools
- gamer: dx + Sunshine (game streaming host)

This system's edition: cat /usr/share/starhaven/edition
Where each app comes from: /usr/share/starhaven/routes.tsv

Switching edition replaces the system image and keeps your home folder. Other
editions are published once they are built; `sudo bootc switch <image>` then
moves to one, and `sudo bootc rollback` goes back.
