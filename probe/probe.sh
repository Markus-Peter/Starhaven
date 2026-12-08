#!/usr/bin/env bash
# Probe 3: pacman templates, boot backends, and a real signed bootstrap of `base`. Read-only.
set -uo pipefail
sec() { echo; echo "######## $* ########"; }
show() { sec "$1"; if [[ -f $1 ]]; then grep -vE '^\s*$' "$1" | head -"${2:-200}"; else echo MISSING; fi; }
cat > /tmp/p.conf <<'CONF'
[options]
Architecture = x86_64
SigLevel = Never
[omarchy]
Server = https://pkgs.omarchy.org/stable/$arch
[core]
Server = https://stable-mirror.omarchy.org/$repo/os/$arch
[extra]
Server = https://stable-mirror.omarchy.org/$repo/os/$arch
[multilib]
Server = https://stable-mirror.omarchy.org/$repo/os/$arch
CONF
mkdir -p /tmp/db /tmp/x /tmp/s /tmp/o
P="pacman --config /tmp/p.conf --dbpath /tmp/db --disable-sandbox"
$P -Sy >/dev/null 2>&1
fetch() { local u; u=$($P -Spdd "$1" 2>/dev/null | tail -1); mkdir -p "$2"; curl -fsSL --retry 2 "$u" -o /tmp/pkg.tar.zst && tar -xf /tmp/pkg.tar.zst -C "$2" 2>/dev/null; }
fetch omarchy /tmp/x; fetch omarchy-settings /tmp/s
O=/tmp/x/usr/share/omarchy; S=/tmp/s/usr/share/omarchy

sec "default/pacman"; ls -la $S/default/pacman
show $S/default/pacman/pacman-stable.conf 80
show $S/default/pacman/mirrorlist-stable 20

sec "packages in both [omarchy] and core/extra"
comm -12 <($P -Slq omarchy | sort) <($P -Slq core extra multilib | sort) | tr '\n' ' '

sec "boot packages"
for p in omarchy-boot omarchy-boot-systemd systemd-boot-omarchy-signed omarchy-boot-secure linux-omarchy; do
    $P -Si "$p" 2>&1 | grep -E '^(Repository|Name|Version|Description|Provides|Depends On|Conflicts With|Replaces|Installed Size)' | sed 's/^/   /'; echo
done
for p in omarchy-boot-systemd systemd-boot-omarchy-signed; do
    sec "files: $p"; rm -rf /tmp/o/*; fetch "$p" /tmp/o
    (cd /tmp/o && find . \( -type f -o -type l \) | grep -v '^\./\.' | sort | head -40)
    [[ -f /tmp/o/.INSTALL ]] && { echo "--- .INSTALL"; grep -vE '^\s*(#|$)' /tmp/o/.INSTALL | head -40; }
done
show /tmp/x/usr/bin/omarchy-boot-backend 60
show $S/default/splash/layouts 60
show $S/default/splash/login-session.env 20
show $S/default/hypr/bootstrap.lua 60
show /tmp/x/usr/bin/omarchy-update 150
show /tmp/x/usr/bin/omarchy-hw-platform 40
sec "closure check with omarchy first"
$P -Sp --print-format '%r/%n %v' base omarchy omarchy-settings 2>&1 | grep -E '^omarchy/' | tr '\n' ' '

sec "REAL bootstrap of base with signatures (as the Containerfile will do)"
set -x
cp /etc/pacman.conf /tmp/stable.conf
awk '/^\[(core|extra|multilib|omarchy|core-testing|extra-testing)\]$/ {skip=1; next} /^\[[^]]+\]$/ {skip=0} !skip {print}' /tmp/stable.conf > /tmp/stable.conf.new && mv /tmp/stable.conf.new /tmp/stable.conf
sed -i '/^[[:space:]]*NoExtract[[:space:]]*=/d' /tmp/stable.conf
cat >> /tmp/stable.conf <<'CONF'

[omarchy]
SigLevel = Required DatabaseOptional
Server = https://pkgs.omarchy.org/stable/$arch

[core]
Server = https://stable-mirror.omarchy.org/$repo/os/$arch

[extra]
Server = https://stable-mirror.omarchy.org/$repo/os/$arch

[multilib]
Server = https://stable-mirror.omarchy.org/$repo/os/$arch
CONF
grep -vE '^\s*(#|$)' /tmp/stable.conf
ls /etc/pacman.d/gnupg 2>&1 | head; pacman-key --list-keys 2>&1 | grep -c '^pub' || true
# trust Omarchy's keyring package by pinned checksum, then populate
KEYRING=omarchy-keyring-20261203-1-any.pkg.tar.zst
curl -fsSL "https://pkgs.omarchy.org/stable/x86_64/$KEYRING" -o "/tmp/$KEYRING"
echo "ff593d83b09465e7424e7d1f7be8a4892e9ddd677d95ffb849d2f4c9a896ad95  /tmp/$KEYRING" | sha256sum -c -
pacman-key --init 2>&1 | tail -2
pacman-key --populate archlinux 2>&1 | tail -2
pacman -U --noconfirm --disable-sandbox "/tmp/$KEYRING" 2>&1 | tail -4
pacman-key --populate omarchy 2>&1 | tail -3
mkdir -p /newroot/var/lib/pacman /newroot/var/log /tmp/cache /tmp/nohooks
cp /tmp/stable.conf /tmp/bootstrap.conf
for hook in /usr/share/libalpm/hooks/*.hook; do ln -s /dev/null "/tmp/nohooks/$(basename "$hook")"; done
sed -i '/^\[options\]$/a HookDir = /tmp/nohooks' /tmp/bootstrap.conf
time pacman --config /tmp/bootstrap.conf --root /newroot --dbpath /newroot/var/lib/pacman --cachedir /tmp/cache \
    --gpgdir /etc/pacman.d/gnupg --logfile /newroot/var/log/pacman.log --disable-sandbox --noconfirm \
    -Sy base 2>&1 | tail -25
set +x
sec "bootstrap result"
ls /newroot; pacman --root /newroot --dbpath /newroot/var/lib/pacman -Q 2>/dev/null | wc -l
pacman --root /newroot --dbpath /newroot/var/lib/pacman -Q pacman glibc systemd archlinux-keyring 2>&1
ls /newroot/usr/share/libalpm/hooks 2>/dev/null | tr '\n' ' '
sec "signed download of omarchy-settings into the new root's cache (verifies the Omarchy key chain)"
pacman --config /tmp/bootstrap.conf --root /newroot --dbpath /newroot/var/lib/pacman --cachedir /tmp/cache \
    --gpgdir /etc/pacman.d/gnupg --disable-sandbox --noconfirm -Sw omarchy-keyring omarchy-speedtest 2>&1 | tail -8
sec "chroot sanity"
chroot /newroot /usr/bin/bash -c 'pacman --version | head -2; getent passwd root; ls /etc/pacman.d' 2>&1 | head
sec done
exit 0
