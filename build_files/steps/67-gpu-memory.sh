#!/usr/bin/env bash
# More GPU memory for local AI on integrated AMD GPUs (starhaven-gpu-memory),
# in the DX edition and up. The command and its first-boot default are not part
# of mini.
set -xeuo pipefail

tool=/usr/bin/starhaven-gpu-memory
unit=/usr/lib/systemd/system/starhaven-gpu-memory.service
test -x "${tool}"
test -f "${unit}"

if [[ ${EDITION} == mini ]]; then
    rm -f "${tool}" "${unit}"
    echo "mini: no GPU memory command"
    exit 0
fi

# The setting is a module option in /etc/modprobe.d, so ttm must be a module
# with that option (80-initramfs.sh keeps it out of the initramfs).
mapfile -t kernels < <(find /usr/lib/modules -mindepth 1 -maxdepth 1 -type d -printf '%f\n')
test "${#kernels[@]}" = 1
kver=${kernels[0]}
ttm=$(modinfo -k "${kver}" -n ttm)
[[ ${ttm} == */ttm.ko* ]]
if grep -q '/ttm\.ko' "/usr/lib/modules/${kver}/modules.builtin"; then
    echo "FAIL: ttm is built into the kernel; /etc/modprobe.d cannot set pages_limit" >&2
    exit 1
fi
modinfo -k "${kver}" -F parm ttm | grep -q '^pages_limit:'

# --- the arithmetic ------------------------------------------------------------------
# RAM in KiB -> expected "auto" result in 4 KiB pages ("default" = kernel default stays).
gib=1048576
expect() { # expect <MemTotal KiB> <result>
    local got
    got=$(STARHAVEN_GPU_MEMORY_MEMTOTAL_KIB=$1 "${tool}" auto --dry-run)
    if [[ ${got} != "$2" ]]; then
        echo "FAIL: auto for $1 KiB gives ${got}, expected $2" >&2
        exit 1
    fi
}
expect $(( 16 * gib )) default
expect $(( 32 * gib )) default
expect $(( 64 * gib )) $(( 48 * gib / 4 ))            # 16 GiB stay for the system
expect 97937818 19587563                               # 93.4 GiB: 20 % stay (74.7 GiB for the GPU)
expect $(( 128 * gib )) 26843545                       # 20 % stay (102.4 GiB for the GPU)

# set: at least 8 GiB stay for the system.
conf=/tmp/gpu-memory-test.conf
export STARHAVEN_GPU_MEMORY_CONF=${conf}
STARHAVEN_GPU_MEMORY_MEMTOTAL_KIB=$(( 64 * gib )) "${tool}" set 56
grep -qx "options ttm pages_limit=$(( 56 * gib / 4 ))" "${conf}"
if STARHAVEN_GPU_MEMORY_MEMTOTAL_KIB=$(( 64 * gib )) "${tool}" set 57; then
    echo "FAIL: set 57 on 64 GiB must be refused" >&2
    exit 1
fi
"${tool}" reset
test ! -e "${conf}"

# --- the detection, on made-up PCI trees ------------------------------------------------
fake=/tmp/gpu-memory-sys
pci() { # pci <tree> <address> <class> <vendor>
    install -d "${fake}/$1/bus/pci/devices/$2"
    echo "$3" > "${fake}/$1/bus/pci/devices/$2/class"
    echo "$4" > "${fake}/$1/bus/pci/devices/$2/vendor"
}
# A Ryzen laptop: GPU, its HDMI audio, the processor's security chip and USB on one slot.
pci apu 0000:66:00.0 0x038000 0x1002
pci apu 0000:66:00.1 0x040300 0x1002
pci apu 0000:66:00.2 0x108000 0x1022
pci apu 0000:66:00.4 0x0c0330 0x1022
# A desktop with a Radeon card only.
pci card 0000:03:00.0 0x030000 0x1002
pci card 0000:03:00.1 0x040300 0x1002
# A laptop with both an integrated AMD GPU and an NVIDIA one.
pci hybrid 0000:66:00.0 0x038000 0x1002
pci hybrid 0000:66:00.2 0x108000 0x1022
pci hybrid 0000:01:00.0 0x030000 0x10de
# A virtual machine.
pci vm 0000:00:01.0 0x030000 0x1af4

STARHAVEN_GPU_MEMORY_SYSFS=${fake}/apu "${tool}" detect
for tree in card hybrid vm; do
    if STARHAVEN_GPU_MEMORY_SYSFS=${fake}/${tree} "${tool}" detect; then
        echo "FAIL: ${tree} must not count as an integrated-AMD-only machine" >&2
        exit 1
    fi
done

# First boot on such a machine writes the value once; a reset is not undone.
export STARHAVEN_GPU_MEMORY_STAMP=/tmp/gpu-memory-test.done
STARHAVEN_GPU_MEMORY_SYSFS=${fake}/apu STARHAVEN_GPU_MEMORY_MEMTOTAL_KIB=97937818 "${tool}" auto --first-boot
grep -qx "options ttm pages_limit=19587563" "${conf}"
test -e "${STARHAVEN_GPU_MEMORY_STAMP}"
STARHAVEN_GPU_MEMORY_SYSFS=${fake}/apu STARHAVEN_GPU_MEMORY_MEMTOTAL_KIB=97937818 "${tool}" status
"${tool}" reset
# ... and on the others nothing.
rm -f "${STARHAVEN_GPU_MEMORY_STAMP}"
STARHAVEN_GPU_MEMORY_SYSFS=${fake}/hybrid STARHAVEN_GPU_MEMORY_MEMTOTAL_KIB=97937818 "${tool}" auto --first-boot
test ! -e "${conf}"
rm -rf "${fake}" "${STARHAVEN_GPU_MEMORY_STAMP}"
unset STARHAVEN_GPU_MEMORY_CONF STARHAVEN_GPU_MEMORY_STAMP

test ! -e /etc/modprobe.d/starhaven-gpu-memory.conf
systemctl enable starhaven-gpu-memory.service
