#!/usr/bin/env bash
# Build the installer ISO for one published image.
#   build-iso.sh <image ref to install from> <update ref of the installed system> <name> <out.iso>
# Needs root podman, skopeo, mksquashfs, xorriso, mtools, dosfstools.
#
# On the ISO:
#   LiveOS/squashfs.img   the live system (the image plus iso/Containerfile.live)
#   starhaven/image       the image as an OCI directory, the installer's source
#   starhaven/target      where the installed system gets its updates
#   EFI partition         systemd-boot, the kernel, an initramfs that can boot from the medium
# UEFI only, not signed (Secure Boot off), like the installed system.
set -euo pipefail

IMAGE=$1
TARGET=$2
NAME=$3
OUT=$4
LABEL=STARHAVEN
here=$(cd "$(dirname "$0")/.." && pwd)
work=${WORK:-${here}/iso-work}
sudo rm -rf "${work}"
mkdir -p "${work}/iso/LiveOS" "${work}/iso/starhaven" "${work}/boot"

echo "::group::live system image"
sudo podman pull -q "${IMAGE}"
sudo podman build -q -t localhost/starhaven-live --build-arg "IMAGE=${IMAGE}" -f "${here}/iso/Containerfile.live" "${here}"
echo "::endgroup::"

echo "::group::kernel and live initramfs"
sudo podman run --rm -v "${work}/boot:/out" localhost/starhaven-live bash -euo pipefail -c '
    kver=$(ls /usr/lib/modules)
    mkdir -p /var/tmp
    dracut --list-modules 2>/dev/null | grep -E "^(dmsquash-live|overlayfs|dm|img-lib|rootfs-block)$" | tr "\n" " "; echo
    add="dmsquash-live"
    if dracut --list-modules 2>/dev/null | grep -qx overlayfs; then add="${add} overlayfs"; fi
    dracut --force --no-hostonly --kver "${kver}" --add "${add}" --omit "bootc" /out/initramfs-live.img
    cp "/usr/lib/modules/${kver}/vmlinuz" /out/vmlinuz
    cp /usr/lib/systemd/boot/efi/systemd-bootx64.efi /out/BOOTX64.EFI
    lsinitrd /out/initramfs-live.img | grep -c -E "dmsquash|squashfs|iso9660|overlay" || true
    ls -l /out
'
echo "::endgroup::"

echo "::group::live root file system"
mnt=$(sudo podman image mount localhost/starhaven-live)
sudo mksquashfs "${mnt}" "${work}/iso/LiveOS/squashfs.img" -comp zstd -Xcompression-level 10 -noappend -quiet -no-progress
sudo podman image unmount localhost/starhaven-live > /dev/null
ls -l "${work}/iso/LiveOS/squashfs.img"
echo "::endgroup::"

echo "::group::image to install"
sudo skopeo copy --preserve-digests "docker://${IMAGE}" "oci:${work}/iso/starhaven/image"
printf '%s\n' "${TARGET}" | sudo tee "${work}/iso/starhaven/target" > /dev/null
printf '%s\n' "${NAME}" | sudo tee "${work}/iso/starhaven/name" > /dev/null
sudo du -sh "${work}/iso/starhaven/image"
echo "::endgroup::"

echo "::group::boot partition and ISO"
size=$(( ( $(sudo stat -c %s "${work}/boot/initramfs-live.img") + $(sudo stat -c %s "${work}/boot/vmlinuz") ) / 1048576 + 48 ))
esp=${work}/efi.img
truncate -s "${size}M" "${esp}"
mkfs.vfat -F 32 -n STARHAVENEFI "${esp}" > /dev/null
mkdir -p "${work}/loader/entries"
printf 'timeout 5\ndefault starhaven-install.conf\n' > "${work}/loader/loader.conf"
cat > "${work}/loader/entries/starhaven-install.conf" <<ENTRY
title   Install ${NAME}
linux   /vmlinuz
initrd  /initramfs-live.img
options root=live:CDLABEL=${LABEL} rd.live.image rd.live.overlay.overlayfs=1 quiet
ENTRY
sudo chmod a+r "${work}/boot/"*
mmd -i "${esp}" ::/EFI ::/EFI/BOOT ::/loader ::/loader/entries
mcopy -i "${esp}" "${work}/boot/BOOTX64.EFI" ::/EFI/BOOT/BOOTX64.EFI
mcopy -i "${esp}" "${work}/boot/vmlinuz" "${work}/boot/initramfs-live.img" ::/
mcopy -i "${esp}" "${work}/loader/loader.conf" ::/loader/loader.conf
mcopy -i "${esp}" "${work}/loader/entries/starhaven-install.conf" ::/loader/entries/

sudo xorriso -as mkisofs -o "${OUT}" -R -iso-level 3 -V "${LABEL}" \
    -append_partition 2 C12A7328-F81F-11D2-BA4B-00A0C93EC93B "${esp}" \
    -appended_part_as_gpt \
    -e --interval:appended_partition_2:all:: -no-emul-boot \
    -partition_offset 16 \
    "${work}/iso" 2>&1 | tail -4
sudo chmod a+r "${OUT}"
ls -l "${OUT}"
echo "::endgroup::"
