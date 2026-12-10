#!/usr/bin/env bash
# Generic (not host-only) initramfs with the bootc dracut module (from bootcrew/mono).
set -xeuo pipefail

mkdir -p /usr/lib/dracut/dracut.conf.d/
printf "systemdsystemconfdir=/etc/systemd/system\nsystemdsystemunitdir=/usr/lib/systemd/system\n" \
    > /usr/lib/dracut/dracut.conf.d/30-starhaven-fix-bootc-module.conf
printf 'reproducible=yes\nhostonly=no\ncompress=zstd\nadd_dracutmodules+=" bootc "\n' \
    > /usr/lib/dracut/dracut.conf.d/30-starhaven-bootc-container-build.conf

# Boot splash: Plymouth with the theme 75-boot.sh set as default. (Omarchy's own
# splash is built for mkinitcpio and is not used.) Named explicitly, so dracut
# fails instead of leaving it out.
printf 'add_dracutmodules+=" plymouth "\n' \
    > /usr/lib/dracut/dracut.conf.d/31-starhaven-plymouth.conf
# Plymouth brings dracut's drm module, which would add every GPU driver with its
# firmware (about 150 MB). Kernel and initramfs live on the EFI system partition,
# twice (current image and rollback), so the big drivers stay out: the splash
# draws on the firmware framebuffer (kernel argument plymouth.use-simpledrm) and
# the GPU driver loads from the system, as before. Small drivers for virtual
# machines stay in.
printf 'omit_drivers+=" amdgpu radeon i915 xe nouveau nvidia nvidia_drm nvidia_modeset nvidia_uvm nova_core nova_drm "\n' \
    > /usr/lib/dracut/dracut.conf.d/32-starhaven-no-gpu-drivers.conf

# The image has exactly one kernel.
mapfile -t kernels < <(find /usr/lib/modules -mindepth 2 -maxdepth 2 -name vmlinuz -printf '%h\n')
test "${#kernels[@]}" -eq 1
kver="$(basename "${kernels[0]}")"

# ttm (the GPU memory manager) must load from the system, never from the
# initramfs: its limit is a machine's own setting in /etc/modprobe.d
# (starhaven-gpu-memory), which the initramfs does not have. A few small
# drivers for virtual machines need ttm and would bring it in, so they and
# ttm stay out; they load from the system like the big GPU drivers.
mapfile -t ttm_users < <(grep -E ':.*/ttm\.ko' "/usr/lib/modules/${kver}/modules.dep" \
    | cut -d: -f1 | sed -e 's#.*/##' -e 's#\.ko.*$##' | tr '-' '_' | sort -u)
test "${#ttm_users[@]}" -ge 3
printf 'omit_drivers+=" ttm %s "\n' "${ttm_users[*]}" \
    > /usr/lib/dracut/dracut.conf.d/33-starhaven-no-ttm.conf
cat /usr/lib/dracut/dracut.conf.d/33-starhaven-no-ttm.conf

dracut --force --kver "${kver}" "/usr/lib/modules/${kver}/initramfs.img"

# The initramfs carries Plymouth and the theme.
lsinitrd "/usr/lib/modules/${kver}/initramfs.img" > /tmp/initramfs.txt
ls -lh "/usr/lib/modules/${kver}/initramfs.img"
grep -E 'plymouth' /tmp/initramfs.txt | awk '{print $NF}' | sed -n '1,40p'
grep -qE '/plymouthd$' /tmp/initramfs.txt
grep -q 'usr/share/plymouth/themes/starhaven-placeholder/starhaven-placeholder.plymouth' /tmp/initramfs.txt
grep -q 'usr/share/plymouth/themes/starhaven-placeholder/watermark.png' /tmp/initramfs.txt
grep -q 'two-step.so' /tmp/initramfs.txt
# ... and not ttm.
if grep -E '/ttm\.ko' /tmp/initramfs.txt; then
    echo "FAIL: ttm is in the initramfs (see the comment above)" >&2
    exit 1
fi
grep -E 'drivers/gpu/.*\.ko' /tmp/initramfs.txt | awk '{print $NF}' | sed 's#.*/##' | tr '\n' ' ' || true
# Size guard: two of these plus two kernels must fit on the EFI system partition.
size_mb=$(( $(stat -c %s "/usr/lib/modules/${kver}/initramfs.img") / 1048576 ))
echo "initramfs: ${size_mb} MiB"
grep -cE 'amdgpu|i915|nouveau' /tmp/initramfs.txt || true
test "${size_mb}" -le 160
