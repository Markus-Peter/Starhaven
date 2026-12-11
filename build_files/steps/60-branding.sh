#!/usr/bin/env bash
# Identity and placeholder branding. Runs after Omarchy, whose settings package
# replaces /etc/os-release with its own.
# Marks: build_files/branding (made by tools/branding.py).
set -xeuo pipefail

# shellcheck disable=SC1091
source /ctx/build_files/versions.env
brand=/ctx/build_files/branding
O=/usr/share/omarchy

# --- os-release
# Its own system (ID=starhaven) that is Arch underneath (ID_LIKE=arch). Nothing in
# Omarchy or in this image tests for ID=arch (checked 2026-12-11).
# The boot menu shows PRETTY_NAME; only if two entries have the same title does it
# add VERSION_ID in brackets (or, without a version, the long image hash). Edition
# and date in the title keep the entries apart, so neither appears.
grep -q '^ID=arch$' /usr/lib/os-release       # what we start from; a surprise here gets looked at
case ${VARIANT} in
    mini) variant_name="Mini" ;;
    dx) variant_name="DX" ;;
    tuxedo-dx) variant_name="TUXEDO DX" ;;
    *) echo "no display name for variant ${VARIANT}" >&2; exit 1 ;;
esac
# "26.12.11 alpha - Om 4.6.0": build date, milestone (until 1.0), Omarchy version
# (from the pin in versions.env, so it follows every Omarchy update of the image).
version_text="${IMAGE_VERSION}${STARHAVEN_MILESTONE:+ ${STARHAVEN_MILESTONE}} - Om ${OMARCHY_VERSION%-*}"
cat > /usr/lib/os-release <<OSRELEASE
NAME="Starhaven"
PRETTY_NAME="Starhaven ${variant_name} ${version_text}"
VARIANT="${variant_name}"
ID=starhaven
ID_LIKE=arch
VERSION="${version_text}"
VERSION_ID="${IMAGE_VERSION}"
IMAGE_ID=starhaven
IMAGE_VERSION="${IMAGE_VERSION}"
VARIANT_ID=${VARIANT}
ANSI_COLOR="38;2;122;162;247"
HOME_URL="https://github.com/Markus-Peter/Starhaven"
DOCUMENTATION_URL="https://github.com/Markus-Peter/Starhaven#readme"
BUG_REPORT_URL="https://github.com/Markus-Peter/Starhaven/issues"
OSRELEASE
rm -f /etc/os-release
ln -s ../usr/lib/os-release /etc/os-release
(
    . /etc/os-release
    test "${ID}" = starhaven
    test "${ID_LIKE}" = arch
    test "${VERSION_ID}" = "${IMAGE_VERSION}"
    test "${PRETTY_NAME}" = "Starhaven ${variant_name} ${version_text}"
    [[ ${VERSION} =~ ^[0-9]{2}\.[0-9]{2}\.[0-9]{2}(\.[0-9]+)?(\ [a-z]+)?\ -\ Om\ [0-9]+\.[0-9]+ ]]
)

# --- Wordmark on the login screen and startup cover (same 81x19 pixel grid)
python3 - "${O}/default/splash/ui/Logo.qml" "${brand}/wordmark.path" <<'PY'
import re, sys
qml, path = sys.argv[1], open(sys.argv[2]).read().strip()
text = open(qml).read()
new, n = re.subn(r'(readonly property string wordmarkPath: )"[^"]*"', lambda m: m.group(1) + '"' + path + '"', text)
assert n == 1, "wordmarkPath not found in Logo.qml"
open(qml, "w").write(new.replace("The Omarchy wordmark from logo.svg", "The Starhaven wordmark (build_files/branding)"))
PY
grep -q 'M30 30h' "${O}/default/splash/ui/Logo.qml"

# --- Text logos (screensaver, About) and the SVG
install -m 0644 "${brand}/logo.svg" "${O}/logo.svg"
install -m 0644 "${brand}/logo.txt" "${O}/logo.txt"
install -m 0644 "${brand}/icon.txt" "${O}/icon.txt"
install -d /etc/skel/.config/omarchy/branding
install -m 0644 "${brand}/icon.txt" /etc/skel/.config/omarchy/branding/about.txt
install -m 0644 "${brand}/logo.txt" /etc/skel/.config/omarchy/branding/screensaver.txt

# --- Shutdown icon: the star instead of Omarchy's mark
python3 - "${brand}/icon-mask.txt" <<'PY'
import re, sys, glob
rows = [r for r in open(sys.argv[1]).read().split() if r]
mask = "MASK = (\n" + "".join(f'    "{r}",\n' for r in rows) + ")"
done = 0
for f in {*glob.glob("/usr/bin/omarchy-theme-set-splash-icon"), *glob.glob("/usr/share/omarchy/bin/omarchy-theme-set-splash-icon")}:
    text = open(f).read()
    new, n = re.subn(r"MASK = \(\n(?:\s*\"[#.]+\",\n)+\)", mask, text)
    if n == 1:
        open(f, "w").write(new); done += 1
assert done >= 1, "MASK not found in omarchy-theme-set-splash-icon"
PY

# --- Bar: menu button shows a star instead of Omarchy's mark
bar="${O}/shell/plugins/menu/BarWidget.qml"
grep -q 'fontFamily: "omarchy"' "${bar}"
sed -i -e 's/text: "\\ue900"/text: "\\uf005"/' -e '/fontFamily: "omarchy"/d' "${bar}"
grep -q 'text: "\\uf005"' "${bar}"

# --- About: name the system
sed -i 's/echo \\"Omarchy \$version\\"/echo \\"Starhaven · Omarchy \$version\\"/' /etc/fastfetch/config.jsonc
grep -n 'Starhaven' /etc/fastfetch/config.jsonc || echo "note: fastfetch Omarchy line not found"

# --- Wallpapers: only the theme's unbranded ones (the rocket stays the first)
bg="${O}/themes/${OMARCHY_THEME_KEPT}/backgrounds"
if [[ -d ${bg} ]]; then
    keep="0-liftoff 1-winding-road 3-swirl-buck 4-sunset-lake"
    for f in "${bg}"/* "${bg}"/intros/* "${bg}"/loops/*; do
        [[ -f ${f} ]] || continue
        stem=$(basename "${f%.*}")
        [[ " ${keep} " == *" ${stem} "* ]] || rm -f "${f}"
    done
    ls -R "${bg}"
    test -n "$(ls "${bg}"/0-liftoff.* 2>/dev/null)"
fi

# --- First-boot setup: Omarchy's tagline under the wordmark
tagline='Beautiful, Fun & Agentic Linux by DHH'
grep -qF "${tagline}" /usr/bin/omarchy-provision-owner
sed -i "s/${tagline}/Immutable Arch Linux with the Omarchy desktop/" /usr/bin/omarchy-provision-owner
if grep -q 'by DHH' /usr/bin/omarchy-provision-owner; then
    echo "FAIL: Omarchy's tagline is still on the first-boot screen" >&2
    exit 1
fi
