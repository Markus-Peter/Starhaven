#!/usr/bin/env bash
# Stage 4b: make Omarchy fit a read-only system image.
#  - package and update commands go to bootc / Flathub / the user's home
#    (system_files/usr/lib/starhaven/omarchy, routes in /usr/share/starhaven/routes.tsv)
#    (the menu itself: 70-apps.sh)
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

# Install routes for this edition (apps/apps.tsv -> tools/apps.py).
install -D -m 0644 "/ctx/build_files/generated/${EDITION}/routes.tsv" /usr/share/starhaven/routes.tsv
echo "${EDITION}" > /usr/share/starhaven/edition
# The menu is patched in 70-apps.sh, once every package is in.

systemctl enable starhaven-flatpak-setup.service starhaven-image-status.service
