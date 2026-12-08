#!/usr/bin/env bash
# Probe 4: dry-run of the exact Stage 4 package transaction. Read-only.
set -uo pipefail
sec() { echo; echo "######## $* ########"; }
list() { sed -e 's/#.*//' -e 's/[[:space:]]//g' "$1" | grep -v '^$'; }
{ printf '[options]\nArchitecture = x86_64\nSigLevel = Never\n'; grep -v '^SigLevel' probe/pacman/repos.conf; } > /tmp/p.conf
mkdir -p /tmp/db /tmp/x /tmp/o
P="pacman --config /tmp/p.conf --dbpath /tmp/db --disable-sandbox"
$P -Sy >/dev/null 2>&1
fetch() { local u; u=$($P -Spdd "$1" 2>/dev/null | tail -1); mkdir -p "$2"; curl -fsSL --retry 2 "$u" -o /tmp/pkg.tar.zst && tar -xf /tmp/pkg.tar.zst -C "$2" 2>/dev/null; }
fetch omarchy /tmp/x
mapfile -t MANIFEST < <(list /tmp/x/usr/share/omarchy/install/omarchy-base.packages)
mapfile -t EXCL < <(list probe/packages/omarchy-excluded.txt)
mapfile -t EXTRA < <(list probe/packages/starhaven-extra.txt)
mapfile -t BASE < <(list probe/packages/base.txt)
KEEP=(); for p in "${MANIFEST[@]}"; do [[ " ${EXCL[*]} " == *" $p "* ]] || KEEP+=("$p"); done
sec "counts"; echo "manifest ${#MANIFEST[@]} excluded ${#EXCL[@]} kept ${#KEEP[@]} extra ${#EXTRA[@]} base ${#BASE[@]}"
for p in "${EXCL[@]}"; do [[ " ${MANIFEST[*]} " == *" $p "* ]] || echo "excluded but not in manifest: $p"; done
sec "step A: base"; $P -Sp --print-format '%r/%n' "${BASE[@]}" 2>&1 | wc -l
sec "step B: full transaction (base assumed installed is ignored; whole closure)"
if out=$($P -Sp --print-format '%s %r/%n %v' "${BASE[@]}" omarchy omarchy-settings "${KEEP[@]}" "${EXTRA[@]}" 2>&1); then
    echo "$out" | awk '{t+=$1; n++} END{printf "packages: %d, download: %.0f MiB\n", n, t/1048576}'
    echo "boot/initramfs related:"; echo "$out" | awk '{print $2, $3}' | grep -E '/(mkinitcpio|limine|snapper|linux|dracut|plymouth|systemd-boot|systemd-ukify|omarchy-boot|kmscon|grub|sddm|greetd|jack2|pipewire-jack|hyprland|quickshell|chromium|google-chrome|docker)[^ ]* ' | tr '\n' ';'
    echo; echo "from [omarchy]: $(echo "$out" | awk '{print $2}' | grep -c '^omarchy/')"
    echo "$out" | sort -rn | head -30 | awk '{printf "%8.1f MiB %s %s\n", $1/1048576, $2, $3}'
else
    echo "RESOLUTION FAILED:"; echo "$out" | tail -40
fi
sec "installed size estimate"
$P -Sp --print-format '%n' "${BASE[@]}" omarchy omarchy-settings "${KEEP[@]}" "${EXTRA[@]}" 2>/dev/null | xargs $P -Si 2>/dev/null | awk -F' *: ' '/^Installed Size/{split($2,a," "); s=a[1]; if(a[2]=="KiB")s/=1024; if(a[2]=="GiB")s*=1024; if(a[2]=="B")s/=1048576; t+=s} END{printf "%.0f MiB\n", t}'
sec "omarchy-boot-systemd hooks + plugin"; rm -rf /tmp/o/*; fetch omarchy-boot-systemd /tmp/o
for f in /tmp/o/etc/pacman.d/hooks/*.hook /tmp/o/usr/lib/snapper/plugins/20-omarchy-boot; do echo "--- $f"; head -40 "$f"; done
sec "who needs mkinitcpio / limine in this closure"
for p in mkinitcpio limine; do echo "$p required by (repo-wide): $($P -Sii $p 2>/dev/null | sed -n 's/^Required By *: //p' | head -3 | tr '\n' ' ' | cut -c1-400)"; done
sec "libalpm hooks shipped by closure packages that touch boot"
for p in dracut mkinitcpio systemd-ukify snapper plymouth; do rm -rf /tmp/o/*; fetch "$p" /tmp/o; echo "$p: $(cd /tmp/o && find . -path '*hooks*' -name '*.hook' | tr '\n' ' ')"; done
sec "omarchy-done / omarchy-theme-set-splash / omarchy-system-wait-drm heads"
for f in omarchy-done omarchy-theme-set-splash omarchy-system-wait-drm omarchy-version; do echo "--- $f"; grep -vE '^\s*$' /tmp/x/usr/bin/$f 2>/dev/null | head -45; done
sec done; exit 0
