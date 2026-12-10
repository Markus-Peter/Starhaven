#!/usr/bin/env bash
# TUXEDO spin: TUXEDO's kernel drivers and the TUXEDO Control Center (TCC).
#
# Drivers: TUXEDO ships source only (for DKMS). An image system cannot compile
# at install time, so the modules are built here for the image's kernel (not the
# build machine's), and the kernel headers leave the image again.
# TCC: TUXEDO's own package, unpacked; Arch has it only in the AUR.
# Both are pinned in build_files/versions.env. Licences: GPL-2.0-or-later / GPL-3.0.
set -xeuo pipefail

# shellcheck disable=SC1091
source /ctx/build_files/versions.env

mapfile -t kernels < <(find /usr/lib/modules -mindepth 1 -maxdepth 1 -type d -printf '%f\n')
test "${#kernels[@]}" = 1
kver=${kernels[0]}
moddir=/usr/lib/modules/${kver}

# Not under /tmp: that is a tmpfs during the build and may be mounted noexec.
work=/starhaven-tuxedo-build
rm -rf "${work}"
install -d "${work}"
trap 'rm -rf "${work}"' EXIT

fetch() { # fetch <url> <sha256> <file>
    curl -fsSL --retry 3 -o "$3" "$1"
    echo "$2  $3" | sha256sum -c -
}

# --- 1. kernel drivers -------------------------------------------------------------
if pacman -Q linux-headers 2>/dev/null; then
    echo "FAIL: linux-headers is already in the image; this step expects to add and remove it" >&2
    exit 1
fi
pacman -Qq > "${work}/packages-before.txt"
pacman -S --needed --noconfirm linux-headers
# The headers must be the image kernel's, never a newer one.
test "$(pacman -Q linux | cut -d' ' -f2)" = "$(pacman -Q linux-headers | cut -d' ' -f2)"
test -d "${moddir}/build"

fetch "https://gitlab.com/tuxedocomputers/development/packages/tuxedo-drivers/-/archive/v${TUXEDO_DRIVERS_VERSION}/tuxedo-drivers-v${TUXEDO_DRIVERS_VERSION}.tar.gz" \
    "${TUXEDO_DRIVERS_SHA256}" "${work}/drivers.tar.gz"
tar -xf "${work}/drivers.tar.gz" -C "${work}"
src=${work}/tuxedo-drivers-v${TUXEDO_DRIVERS_VERSION}
test -d "${src}/src"

make -C "${moddir}/build" M="${src}/src" modules -j"$(nproc)" > "${work}/build.log" 2>&1 || {
    sed -n '1,200p' "${work}/build.log"
    exit 1
}
sed -n '$p' "${work}/build.log"

# "updates" wins over the kernel's own copies of the same module
# (7.3 has tuxedo_nb04_wmi_ab itself).
dest=${moddir}/updates/tuxedo
install -d "${dest}"
find "${src}/src" -name '*.ko' -exec install -m 0644 -t "${dest}" {} +
count=$(find "${dest}" -name '*.ko' | wc -l)
test "${count}" -ge 20
depmod -a "${kver}"

for module in tuxedo_keyboard tuxedo_io uniwill_wmi clevo_wmi clevo_acpi tuxedo_nb04_wmi_ab; do
    file=$(modinfo -k "${kver}" -n "${module}")
    # modinfo names the path through /lib, a link to /usr/lib.
    [[ ${file} == */updates/tuxedo/"${module}".ko ]]
    vermagic=$(modinfo -k "${kver}" -F vermagic "${module}")
    [[ ${vermagic} == "${kver} "* ]]
done

# TUXEDO's own settings for these drivers: the module blacklist, udev rules, key maps.
for dir in modprobe.d udev/rules.d udev/hwdb.d; do
    test -d "${src}/files/usr/lib/${dir}"
    install -d "/usr/lib/${dir}"
    find "${src}/files/usr/lib/${dir}" -type f -exec install -m 0644 -t "/usr/lib/${dir}" {} +
done
test -f /usr/lib/modprobe.d/tuxedo-drivers-backlist-upstream-conflicts.conf
systemd-hwdb --usr update

# The headers (and what came with them) leave again.
pacman -Rns --noconfirm linux-headers
pacman -Qq > "${work}/packages-after.txt"
# Removing them took nothing else along, and left nothing behind.
diff -u "${work}/packages-before.txt" "${work}/packages-after.txt"
test ! -e "${moddir}/build"
test "$(find "${dest}" -name '*.ko' | wc -l)" = "${count}"

# --- 2. TUXEDO Control Center -------------------------------------------------------
# libayatana-appindicator: the tray icon. xrandr, upower, nss, gtk3, libxss are in the image.
pacman -S --needed --noconfirm libayatana-appindicator
for package in libxss nss gtk3 upower xorg-xrandr; do pacman -Q "${package}"; done

fetch "https://rpm.tuxedocomputers.com/fedora/45/x86_64/base/tuxedo-control-center_${TCC_VERSION}.rpm" \
    "${TCC_SHA256}" "${work}/tcc.rpm"
install -d "${work}/tcc"
bsdtar -xf "${work}/tcc.rpm" -C "${work}/tcc"

# The package's files outside /opt must be exactly these; a new version that
# adds or drops one gets looked at.
( cd "${work}/tcc" && find etc usr \( -type f -o -type l \) | sort ) > "${work}/tcc-files.txt"
diff -u /ctx/build_files/hardware/tuxedo-tcc-files.txt "${work}/tcc-files.txt"

test ! -e /opt/tuxedo-control-center
cp -a "${work}/tcc/opt/tuxedo-control-center" /opt/
chown -R root:root /opt/tuxedo-control-center
chmod -R u+rwX,go+rX,go-w /opt/tuxedo-control-center
chmod 4755 /opt/tuxedo-control-center/chrome-sandbox
while read -r file; do
    install -D -m 0644 "${work}/tcc/${file}" "/${file}"
done < "${work}/tcc-files.txt"
ln -s /opt/tuxedo-control-center/tuxedo-control-center /usr/bin/tuxedo-control-center

tccd=/opt/tuxedo-control-center/resources/dist/tuxedo-control-center/data/service/tccd
test -x "${tccd}"
test -x /opt/tuxedo-control-center/tuxedo-control-center
grep -q "^ExecStart=${tccd} " /usr/lib/systemd/system/tccd.service
for binary in /opt/tuxedo-control-center/tuxedo-control-center "${tccd}"; do
    if ldd "${binary}" | grep 'not found'; then
        echo "FAIL: ${binary} misses libraries" >&2
        exit 1
    fi
done
grep -E '^(Exec|Name|Icon)=' /usr/share/applications/com.tuxedocomputers.tcc.desktop
systemctl enable tccd.service tccd-sleep.service

pacman -S --clean --noconfirm

# --- record ---------------------------------------------------------------------------
{
    echo "tuxedo-drivers ${TUXEDO_DRIVERS_VERSION} (${count} modules for ${kver})"
    echo "tuxedo-control-center ${TCC_VERSION}"
} > /usr/share/starhaven/hardware-software.txt
cat /usr/share/starhaven/hardware-software.txt
du -sh /opt/tuxedo-control-center "${dest}"
