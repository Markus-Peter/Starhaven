#!/usr/bin/env bash
# Stage 4: Omarchy (pinned), its package list minus build_files/packages/omarchy-excluded.txt,
# plus build_files/packages/starhaven-extra.txt. One Omarchy theme stays.
set -xeuo pipefail

# shellcheck disable=SC1091
source /ctx/build_files/versions.env
# shellcheck disable=SC1091
source /ctx/build_files/lib.sh

export OMARCHY_PATH=/usr/share/omarchy
lists=/ctx/build_files/packages

# --- 1. Omarchy itself, pinned: download and check ---------------------------
work=/tmp/omarchy-pkgs
mkdir -p "${work}"
fetch_pinned() { # <package name> <sha256>
    local file="$1-${OMARCHY_VERSION}-x86_64.pkg.tar.zst"
    curl -fsSL --retry 3 "https://pkgs.omarchy.org/stable/x86_64/${file}" -o "${work}/${file}"
    curl -fsSL --retry 3 "https://pkgs.omarchy.org/stable/x86_64/${file}.sig" -o "${work}/${file}.sig"
    echo "$2  ${work}/${file}" | sha256sum -c -
}
fetch_pinned omarchy "${OMARCHY_SHA256}"
fetch_pinned omarchy-settings "${OMARCHY_SETTINGS_SHA256}"
omarchy_pkg="${work}/omarchy-${OMARCHY_VERSION}-x86_64.pkg.tar.zst"
settings_pkg="${work}/omarchy-settings-${OMARCHY_VERSION}-x86_64.pkg.tar.zst"

# --- 2. Packages: Omarchy's list minus ours-excluded, plus our extras --------
# Read Omarchy's list straight from the pinned package, so everything installs
# in one transaction (pacman then picks providers once, for the whole set).
# starhaven-extra.txt brings omarchy-boot-systemd, which provides the
# "omarchy-boot" that `omarchy` needs - without Limine and its hooks.
bsdtar -xOf "${omarchy_pkg}" usr/share/omarchy/install/omarchy-base.packages > "${work}/omarchy-base.packages"
mapfile -t manifest < <(pkglist "${work}/omarchy-base.packages")
mapfile -t excluded < <(pkglist "${lists}/omarchy-excluded.txt")
mapfile -t extra < <(pkglist "${lists}/starhaven-extra.txt")
test "${#manifest[@]}" -gt 100

keep=()
for package in "${manifest[@]}"; do
    [[ " ${excluded[*]} " == *" ${package} "* ]] || keep+=("${package}")
done
for package in "${excluded[@]}"; do
    [[ " ${manifest[*]} " == *" ${package} "* ]] ||
        echo "note: ${package} is excluded but no longer in Omarchy's list"
done
echo "Omarchy list: ${#manifest[@]} packages, excluded ${#excluded[@]}, installing ${#keep[@]} + ${#extra[@]} extra"

pacman -S --noconfirm --needed "${keep[@]}" "${extra[@]}"

# omarchy-boot-systemd's two kernel hooks would build Omarchy boot images
# (already overridden in 00-pacman.sh; removed so nothing depends on that).
rm -f /etc/pacman.d/hooks/60-mkinitcpio-remove.hook /etc/pacman.d/hooks/90-mkinitcpio-install.hook

# --- 3. Install the pinned Omarchy packages -----------------------------------
pacman -U --noconfirm "${settings_pkg}" "${omarchy_pkg}"
test "$(pacman -Q omarchy | awk '{print $2}')" = "${OMARCHY_VERSION}"
test "$(pacman -Q omarchy-settings | awk '{print $2}')" = "${OMARCHY_VERSION}"
pacman -S --clean --noconfirm

# --- 4. bootc owns the boot chain -------------------------------------------
# Without its snapper plugin Omarchy reports the boot backend "none" and leaves
# boot images, ESP and boot entries alone.
rm -f /usr/lib/snapper/plugins/20-omarchy-boot
echo "Omarchy boot backend: $(omarchy-boot-backend 2>&1 || true)"
systemctl mask snapper-timeline.timer snapper-cleanup.timer snapper-boot.timer \
    omarchy-boot-sync.service omarchy-boot-confirm.service
rm -f /etc/skel/.config/autostart/limine-snapper-notify.desktop

# --- 5. One Omarchy theme ------------------------------------------------------
test -f "${OMARCHY_PATH}/themes/${OMARCHY_THEME_KEPT}/colors.toml"
find "${OMARCHY_PATH}/themes" -mindepth 1 -maxdepth 1 ! -name "${OMARCHY_THEME_KEPT}" -exec rm -rf {} +
test "$(ls "${OMARCHY_PATH}/themes")" = "${OMARCHY_THEME_KEPT}"
# Every region starts on it (the global region already does).
cat "${OMARCHY_PATH}/default/regions/global/theme"
for region_theme in "${OMARCHY_PATH}"/default/regions/*/theme; do
    [[ ${region_theme} == */global/theme ]] || cp "${OMARCHY_PATH}/default/regions/global/theme" "${region_theme}"
done
ls "${OMARCHY_PATH}/themes/${OMARCHY_THEME_KEPT}" "${OMARCHY_PATH}/themes/${OMARCHY_THEME_KEPT}/backgrounds" || true

# --- 6. Login screen -------------------------------------------------------------
# Omarchy's greeter (Hyprland + Quickshell) under greetd. The image has no user:
# Omarchy's first-boot setup names the owner here once it has made the account
# (omarchy-system-login <user> --autologin); until then the greeter shows the
# first regular user.
if ! omarchy-system-login --reset; then
    echo "note: omarchy-system-login failed, writing its configuration directly"
    install -d /etc/greetd
    cat > /etc/greetd/config.toml <<'CONFIG'
[terminal]
vt = 1
text_mode = false

[general]
service = "omarchy-login"

[default_session]
command = "/usr/share/omarchy/default/splash/greeter"
user = "greeter"
CONFIG
fi
cat /etc/greetd/config.toml
test -x /usr/share/omarchy/default/splash/greeter
test -f /etc/pam.d/omarchy-login
systemctl enable greetd.service

# --- 7. Services Omarchy enables (those whose packages are installed) -------
for unit in cups.socket cups.path avahi-daemon.service power-profiles-daemon.service systemd-oomd.service; do
    systemctl enable "${unit}" || echo "note: could not enable ${unit}"
done
systemctl mask NetworkManager-wait-online.service

# Valhalla lesson: without Omarchy's screensaver the desktop froze at idle.
pacman -Q omarchy-screensaver
launcher=/usr/bin/omarchy-launch-screensaver
[[ -f ${launcher} ]] || launcher=/usr/share/omarchy/bin/omarchy-launch-screensaver
saver=$(sed -n 's/^exec \([^ ]*\) .*/\1/p' "${launcher}")
test -n "${saver}"
test -x "${saver}"

# --- 8. First-boot account setup ---------------------------------------------------
# No user in the image. On first boot starhaven-first-boot arms Omarchy's own
# first-boot setup (language, keyboard, account on tty1, as Omarchy's installer
# asks), which Omarchy ships but does not enable; starhaven-user-setup then adds
# this image's part to each user before the login screen.
install -m 0644 "${OMARCHY_PATH}/install/provisioning/omarchy-provision-owner.service" \
    /usr/lib/systemd/system/omarchy-provision-owner.service
grep -q '^ExecStart=/usr/bin/omarchy-provision-owner$' /usr/lib/systemd/system/omarchy-provision-owner.service
test -x /usr/bin/omarchy-provision-owner
command -v kmscon
systemctl enable omarchy-provision-owner.service starhaven-first-boot.service starhaven-user-setup.service

# --- 9. Record what went in ----------------------------------------------------
install -d /usr/share/starhaven
pacman -Q > /usr/share/starhaven/packages.txt
printf '%s\n' "${excluded[@]}" > /usr/share/starhaven/omarchy-excluded.txt
wc -l /usr/share/starhaven/packages.txt
pacman -Q omarchy omarchy-settings omarchy-boot-systemd hyprland quickshell greetd uwsm chromium linux
