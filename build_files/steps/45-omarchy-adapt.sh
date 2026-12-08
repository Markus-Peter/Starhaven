#!/usr/bin/env bash
# Stage 4b: make Omarchy fit a read-only system image.
#  - package and update commands go to bootc / Flathub / the user's home
#    (system_files/usr/lib/starhaven/omarchy, routes in /usr/share/starhaven/routes.tsv)
#  - menu labels and entries that do not apply (build_files/menu-patch.json)
set -xeuo pipefail

overrides=/usr/lib/starhaven/omarchy
test -d "${overrides}"

# Keep Omarchy's originals for reference.
install -d /usr/lib/starhaven/omarchy-original
for script in "${overrides}"/*; do
    name=$(basename "${script}")
    test -e "/usr/bin/${name}"   # an Omarchy update that renames a command fails the build
    cp -a "/usr/bin/${name}" "/usr/lib/starhaven/omarchy-original/${name}"
    install -m 0755 "${script}" "/usr/bin/${name}"
    # Omarchy also looks in its own bin directory first.
    packaged=/usr/share/omarchy/bin/${name}
    if [[ ! -L /usr/share/omarchy/bin ]] && [[ -e ${packaged} || -L ${packaged} ]] &&
       ! [[ ${packaged} -ef /usr/bin/${name} ]]; then
        ln -sfn "/usr/bin/${name}" "${packaged}"
    fi
    cmp -s "${script}" "$(readlink -f "/usr/bin/${name}")"
done
ls -la /usr/share/omarchy/bin | head -5 || true

# Menu
menu=$(find /usr/share/omarchy -name omarchy-menu.jsonc -path '*default/omarchy/*' | head -1)
test -n "${menu}"
python3 /ctx/build_files/menu-patch.py "${menu}" /ctx/build_files/menu-patch.json

# Omarchy's channel switcher rewrites pacman.conf; not on an image.
test -f /usr/share/starhaven/routes.tsv

systemctl enable starhaven-flatpak-setup.service starhaven-image-status.service
