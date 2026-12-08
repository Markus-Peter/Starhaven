#!/usr/bin/env bash
# Read-only inspection of Omarchy's stable channel. Prints to the job log.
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
mkdir -p /tmp/db /tmp/x /tmp/s /tmp/k
P="pacman --config /tmp/p.conf --dbpath /tmp/db --disable-sandbox"

sec sync; $P -Sy 2>&1 | tail -8
sec "omarchy repo listing"; $P -Sl omarchy
sec "pkg info"; $P -Si omarchy omarchy-settings omarchy-keyring 2>&1
sec "versions on stable mirror"
for p in linux linux-headers glibc pacman rust ostree composefs dracut hyprland uwsm quickshell greetd greetd-tuigreet sddm flatpak mkinitcpio limine plymouth podman skopeo; do
    printf '%-18s %s\n' "$p" "$($P -Si "$p" 2>/dev/null | awk -F': ' '/^Repository/{r=$2} /^Version/{v=$2} /^Build Date/{d=$2} END{print r, v, "|", d}')"
done
sec "frozen 4.5.0-3 still there?"
for f in omarchy-4.5.0-3-x86_64.pkg.tar.zst omarchy-settings-4.5.0-3-x86_64.pkg.tar.zst; do
    echo "$f -> $(curl -s -o /dev/null -w '%{http_code}' -I "https://pkgs.omarchy.org/stable/x86_64/$f")"
done

sec "download current omarchy + omarchy-settings + keyring"
$P -Spdd omarchy omarchy-settings omarchy-keyring | tee /tmp/urls
while read -r u; do
    f=${u##*/}
    curl -fsSL --retry 2 "$u" -o "/tmp/$f" && sha256sum "/tmp/$f"
    curl -fsSL --retry 2 "$u.sig" -o "/tmp/$f.sig" && echo "sig ok: $f.sig"
done < /tmp/urls
for f in /tmp/omarchy-*.pkg.tar.zst; do
    case "$(basename "$f")" in
        omarchy-settings-*) tar -xf "$f" -C /tmp/s ;;
        omarchy-keyring-*) tar -xf "$f" -C /tmp/k ;;
        omarchy-[0-9]*) tar -xf "$f" -C /tmp/x ;;
    esac
done

sec ".PKGINFO omarchy"; cat /tmp/x/.PKGINFO
sec ".INSTALL omarchy"; cat /tmp/x/.INSTALL 2>/dev/null || echo none
sec ".PKGINFO settings"; cat /tmp/s/.PKGINFO
sec ".INSTALL settings"; cat /tmp/s/.INSTALL 2>/dev/null || echo none
sec "keyring files"; find /tmp/k -type f | sort; cat /tmp/k/usr/share/pacman/keyrings/*-trusted 2>/dev/null

sec "omarchy: files outside usr/share/omarchy and usr/bin"
(cd /tmp/x && find . \( -type f -o -type l \) | grep -vE '^\./usr/share/omarchy/|^\./usr/bin/' | sort | head -150)
sec "settings: all files"; (cd /tmp/s && find . \( -type f -o -type l \) | sort | head -300)

O=/tmp/x/usr/share/omarchy
sec "version"; cat $O/version 2>/dev/null
sec "top of usr/share/omarchy"; ls $O
sec "install tree"; (cd $O && find install -maxdepth 2 | sort)
sec "bins of interest"
ls /tmp/x/usr/bin | grep -E 'apply|provision|setup|omarchy-system|omarchy-update|omarchy-pkg|omarchy-hw-platform|omarchy-launch|omarchy-theme-default|omarchy-session|^omarchy$' | tr '\n' ' '
echo; echo "total bins: $(ls /tmp/x/usr/bin | wc -l)"
sec "themes"; ls $O/themes
sec "icons"; ls $O/icons 2>/dev/null
sec "session files"
find /tmp/x /tmp/s -name '*.desktop' -path '*sessions*' -exec sh -c 'echo "== $1"; cat "$1"' _ {} \;

for f in install/omarchy-base.packages install/omarchy-x86_64-only.packages install/omarchy-other.packages; do
    sec "$f"; grep -vE '^\s*(#|$)' "$O/$f" 2>/dev/null | tr '\n' ' '; echo
done

show() { # <path> [max lines]
    sec "$1"
    if [[ -f $1 ]]; then grep -vE '^\s*$' "$1" | head -"${2:-200}"; else echo MISSING; fi
}
for f in omarchy-apply-system omarchy-apply-hardware omarchy-provision-user omarchy-provision-owner \
         omarchy-provision-first-run omarchy-provision-next-boot omarchy-setup-user omarchy-theme-default \
         omarchy-hw-platform omarchy-system-login omarchy-update omarchy-update-system-pkgs omarchy-update-perform; do
    show "/tmp/x/usr/bin/$f" 230
done
for f in config/all.sh login/all.sh post-install/all.sh user/all.sh hardware/all.sh \
         config/enable-services.sh login/greetd.sh login/sddm.sh login/plymouth.sh login/limine-snapper.sh \
         post-install/pacman.sh config/pacman-keyring.sh config/snapper.sh config/theme-system.sh \
         config/firewall.sh config/locale.sh config/language.sh config/region.sh user/theme.sh user/region.sh \
         provisioning/omarchy-provision-owner.service provisioning/omarchy-provision-hardware.service \
         provisioning/setup-form.sh helpers/pacman.sh helpers/as-root.sh helpers/image-target.sh; do
    show "$O/install/$f" 170
done
sec "install top-level scripts"; ls $O/install/*.sh $O/*.sh 2>/dev/null
for f in $O/install/*.sh $O/install.sh; do [[ -f $f ]] && show "$f" 80; done
sec "docs list"; ls $O/docs 2>/dev/null | tr '\n' ' '
sec "default/"; find $O/default -maxdepth 1 | sort | tr '\n' ' '; echo; ls $O/default/splash 2>/dev/null

sec "flathub.flatpakrepo"
curl -fsSL https://dl.flathub.org/repo/flathub.flatpakrepo -o /tmp/f.repo && sha256sum /tmp/f.repo && grep -vE '^GPGKey=' /tmp/f.repo
sec "omarchy key from keys.openpgp.org"
curl -fsSL https://keys.openpgp.org/vks/v1/by-fingerprint/40DFB630FF42BCFFB047046CF0134EE680CAC571 -o /tmp/key.asc \
    && sha256sum /tmp/key.asc && gpg --show-keys --with-fingerprint /tmp/key.asc 2>&1 | head -12
sec done
exit 0
