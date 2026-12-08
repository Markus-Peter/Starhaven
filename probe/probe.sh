#!/usr/bin/env bash
# Probe 2: dependency closure, sizes, boot/greeter/session files. Read-only.
set -uo pipefail
sec() { echo; echo "######## $* ########"; }
cat > /tmp/p.conf <<'CONF'
[options]
Architecture = x86_64
SigLevel = Never
[core]
Server = https://stable-mirror.omarchy.org/$repo/os/$arch
[extra]
Server = https://stable-mirror.omarchy.org/$repo/os/$arch
[multilib]
Server = https://stable-mirror.omarchy.org/$repo/os/$arch
[omarchy]
Server = https://pkgs.omarchy.org/stable/$arch
CONF
mkdir -p /tmp/db /tmp/x /tmp/s /tmp/o
P="pacman --config /tmp/p.conf --dbpath /tmp/db --disable-sandbox"
$P -Sy >/dev/null 2>&1

fetch() { # pkg dir
    local u; u=$($P -Spdd "$1" 2>/dev/null | tail -1); mkdir -p "$2"
    curl -fsSL --retry 2 "$u" -o /tmp/pkg.tar.zst && tar -xf /tmp/pkg.tar.zst -C "$2" 2>/dev/null
}
fetch omarchy /tmp/x; fetch omarchy-settings /tmp/s
O=/tmp/x/usr/share/omarchy; S=/tmp/s/usr/share/omarchy
MANIFEST=$(grep -vE '^\s*(#|$)' $O/install/omarchy-base.packages | tr '\n' ' ')

sec "deps of key packages"
for p in omarchy-boot omarchy-boot-secure omarchy-security-functions owe kernel-modules-hook omarchy-screensaver omarchy-hyprland-titlebars hyprland quickshell greetd omarchy-power-profiles-daemon omarchy-nvim omarchy-local-ai superwhisper-bin google-chrome kmscon chromium; do
    $P -Si "$p" 2>&1 | awk -F' *: ' -v p="$p" '/^Repository/{r=$2} /^Version/{v=$2} /^Depends On/{d=$2} /^Conflicts With/{c=$2} /^Provides/{pr=$2} /^Installed Size/{s=$2} END{print p" ["r" "v", "s"]\n   deps: "d"\n   conflicts: "c" | provides: "pr}'
done

sec "installed size per manifest package (own size, MiB, biggest first)"
$P -Si $MANIFEST 2>/dev/null | awk -F' *: ' '/^Name/{n=$2} /^Repository/{r=$2} /^Installed Size/{split($2,a," "); s=a[1]; if(a[2]=="KiB")s/=1024; if(a[2]=="GiB")s*=1024; if(a[2]=="B")s/=1048576; printf "%9.1f %s/%s\n", s, r, n}' | sort -rn | head -75
sec "manifest packages not found"
for p in $MANIFEST; do $P -Si "$p" >/dev/null 2>&1 || echo "$p"; done

BASE="base linux linux-firmware amd-ucode intel-ucode bubblewrap dracut ostree skopeo podman btrfs-progs e2fsprogs xfsprogs dosfstools dbus dbus-glib glib2 shadow sudo openssh nano less which"
EXTRA="pipewire-pulse pipewire-alsa pipewire-jack mesa vulkan-radeon vulkan-intel qemu-guest-agent spice-vdagent flatpak chromium"
closure() { # label, packages...
    local label=$1; shift
    sec "closure: $label"
    if out=$($P -Sp --print-format '%s %r/%n %v' "$@" 2>&1); then
        echo "$out" | awk '{t+=$1; n++} END{printf "packages: %d, download: %.0f MiB\n", n, t/1048576}'
        echo "$out" | sort -rn | head -25 | awk '{printf "%8.1f MiB %s %s\n", $1/1048576, $2, $3}'
        echo "$out" | awk '{print $2}' | grep -E '/(mkinitcpio|limine|snapper|linux[^/]*|dracut|plymouth|sddm|grub|systemd-boot|kmscon)[^ ]*$' | tr '\n' ' '; echo
    else
        echo "RESOLUTION FAILED:"; echo "$out" | tail -30
    fi
}
closure "base only" $BASE
closure "base + omarchy + omarchy-settings (deps only)" $BASE omarchy omarchy-settings
closure "base + omarchy + full manifest + extra" $BASE omarchy omarchy-settings $MANIFEST $EXTRA
EXCL="google-chrome yay superwhisper-bin libreoffice-fresh obsidian pinta localsend signed dotnet-runtime docker docker-buildx docker-compose ufw-docker omarchy-local-ai pi-coding-agent playwright-cli fcitx5-chewing fcitx5-chinese-addons fcitx5-hangul fcitx5-mozc fcitx5-table-extra mariadb-libs postgresql-libs ruby luarocks lua51 python-poetry-core tesseract tesseract-data-eng"
KEEP=""; for p in $MANIFEST; do case " $EXCL " in *" $p "*) ;; *) KEEP="$KEEP $p";; esac; done
closure "base + omarchy + reduced manifest + extra" $BASE omarchy omarchy-settings $KEEP $EXTRA

for p in omarchy-boot omarchy-boot-secure kernel-modules-hook owe omarchy-power-profiles-daemon; do
    sec "files: $p"; rm -rf /tmp/o/*; fetch "$p" /tmp/o
    (cd /tmp/o && find . \( -type f -o -type l \) | grep -v '^\./\.' | sort | head -60)
    [[ -f /tmp/o/.INSTALL ]] && { echo "--- .INSTALL"; grep -vE '^\s*(#|$)' /tmp/o/.INSTALL | head -60; }
    for h in /tmp/o/usr/share/libalpm/hooks/*.hook; do [[ -f $h ]] && { echo "--- $h"; cat "$h"; }; done
done
sec "all libalpm hooks from: mkinitcpio limine limine-mkinitcpio-hook limine-snapper-sync plymouth"
for p in mkinitcpio limine limine-mkinitcpio-hook limine-snapper-sync plymouth dracut; do
    rm -rf /tmp/o/*; fetch "$p" /tmp/o; echo "== $p: $(cd /tmp/o && find . -path '*libalpm*' -type f | tr '\n' ' ')"
done

show() { sec "$1"; if [[ -f $1 ]]; then grep -vE '^\s*$' "$1" | head -"${2:-200}"; else echo MISSING; fi; }
sec "provision-owner: finalize part"
grep -nE 'provision-user|runuser|setpriv|useradd|usermod|chpasswd|SETUP_CONTEXT|su -|sudo -u|machinectl|groups|system-login' /tmp/x/usr/bin/omarchy-provision-owner | head -40
n=$(grep -n 'omarchy-provision-user' /tmp/x/usr/bin/omarchy-provision-owner | head -1 | cut -d: -f1)
[[ -n $n ]] && sed -n "$((n-45)),$((n+25))p" /tmp/x/usr/bin/omarchy-provision-owner
sec "default/splash"; ls -la $S/default/splash 2>/dev/null
show $S/default/splash/greeter 120
show $S/default/splash/login-session 80
show $S/default/splash/greeter.lua 60
for f in hyprland.lua autostart.lua input.lua; do show /tmp/s/etc/skel/.config/hypr/$f 80; done
show $S/default/hypr/input.lua 70
show $S/default/hypr/autostart.lua 80
show /tmp/x/usr/bin/omarchy-launch-shell 60
show /tmp/x/usr/bin/omarchy-region 40
show /tmp/x/usr/bin/omarchy-apply-pacman 80
show $O/install/helpers/pacman.sh 40
show $O/install/user/first-run/enable-user-units.sh 60
show $O/install/config/firewall.sh 70
show $O/install/config/locale.sh 50
show $O/install/post-install/udev.sh 40
show $O/install/config/docker.sh 30
show $O/install/config/snapper.sh 30
show /tmp/s/etc/pam.d/omarchy-login 30
show /tmp/s/etc/pam.d/greetd-greeter 30
show /tmp/s/etc/profile.d/omarchy.sh 30
show /tmp/s/etc/systemd/system/systemd-user-sessions.service 30
show /tmp/s/etc/systemd/system/greetd.service.d/10-omarchy-wait-drm.conf 20
show /tmp/s/etc/tmpfiles.d/omarchy-nopasswd-sudo.conf 20
show /tmp/s/usr/share/omarchy/etc-overrides/os-release 20
sec "default/regions"; ls $S/default/regions 2>/dev/null | tr '\n' ' '; echo; grep -H . $S/default/regions/*/theme 2>/dev/null | head -20
sec "settings pkg: usr/share/omarchy top"; ls $S; ls $S/default | tr '\n' ' '
sec "theme tokyo-night files"; ls -la $O/themes/tokyo-night
sec "refs to other themes outside themes/"; grep -rnoE '"(catppuccin|gruvbox|nord|kanagawa|everforest|matte-black|rose-pine|ristretto|osaka-jade)[a-z-]*"' $O/shell $S/default /tmp/x/usr/bin 2>/dev/null | head -20
sec done
exit 0
