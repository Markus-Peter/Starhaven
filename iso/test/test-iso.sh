#!/usr/bin/env bash
# Test an installer ISO in QEMU (UEFI, KVM):
#   1. boot it and take a screenshot of the installer menu,
#   2. install unattended to an empty disk (the installer powers off),
#   3. boot the disk without the ISO and check the installed system.
#   test-iso.sh <iso> <update ref the installed system must track> [directory for screenshots]
# Needs qemu-system-x86, OVMF (/usr/share/OVMF), python3, sudo. Prints "ISO-TEST: ok" at the end.
set -uo pipefail

ISO=$1
TARGET=$2
SHOTS=${3:-shots}
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
mkdir -p "${SHOTS}"
fail() { echo "ISO-TEST: FAILED: $*" >&2; stop; exit 1; }

qemu-img create -q -f qcow2 "${work}/disk.qcow2" 24G
cp /usr/share/OVMF/OVMF_VARS_4M.fd "${work}/vars.fd"

start() { # start <name> [extra qemu arguments]
    local name=$1; shift
    sudo qemu-system-x86_64 -enable-kvm -machine q35 -cpu host -m 6144 -smp 4 \
        -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
        -drive if=pflash,format=raw,file="${work}/vars.fd" \
        -drive file="${work}/disk.qcow2",format=qcow2,if=virtio,discard=unmap,detect-zeroes=unmap \
        -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
        -device virtio-serial -chardev socket,path="${work}/qga.sock",server=on,wait=off,id=qga0 \
        -device virtserialport,chardev=qga0,name=org.qemu.guest_agent.0 \
        -qmp unix:"${work}/qmp.sock",server=on,wait=off \
        -device virtio-vga -display none -serial "file:${work}/serial-${name}.log" \
        -pidfile "${work}/qemu.pid" -daemonize "$@"
    sleep 1
    sudo chmod 666 "${work}/qga.sock" "${work}/qmp.sock"
}
running() { sudo kill -0 "$(sudo cat "${work}/qemu.pid" 2>/dev/null)" 2>/dev/null; }
stop() {
    sudo kill "$(sudo cat "${work}/qemu.pid" 2>/dev/null)" 2>/dev/null
    sleep 3
    sudo rm -f "${work}/qga.sock" "${work}/qmp.sock"
}
shot() {
    python3 "${here}/qmp.py" "${work}/qmp.sock" shot "${work}/$1.png" > /dev/null 2>&1
    sudo cat "${work}/$1.png" > "${SHOTS}/$1.png" 2>/dev/null
}
guest() { python3 "${here}/qga.py" "${work}/qga.sock" "$@"; }

echo "=== 1. the installer as a person sees it"
start menu -cdrom "${ISO}"
sleep 8; shot 1-boot-menu
sleep 80; shot 2-installer-menu
stop

echo "=== 2. unattended installation"
start install -cdrom "${ISO}" -smbios type=11,value=io.systemd.credential:starhaven.install.auto=/dev/vda
for i in $(seq 1 180); do
    running || break
    sleep 10
done
if running; then
    shot install-stuck
    sudo tail -30 "${work}/serial-install.log" | tr -d '\r' | cut -c1-200
    fail "the installer did not finish within 30 minutes"
fi
echo "the installation VM ran for about $(( i * 10 )) seconds"
sudo cat "${work}/serial-install.log" | tr -d '\r' | grep -a -A200 'STARHAVEN-INSTALL: unattended' | cut -c1-200 | tail -25
sudo grep -aq 'STARHAVEN-INSTALL: ok' "${work}/serial-install.log" || fail "the installer did not report success"

echo "=== 3. first boot of the installed system (no ISO)"
start first-boot
# Leave the guest agent alone while the system boots: asking before it runs
# can leave it deaf for minutes. Then ask, with pauses between the tries.
up=no
for try in 1 2 3 4 5; do
    sleep 60
    if guest 45 'echo agent up'; then up=yes; break; fi
done
shot 3-first-boot
[[ ${up} == yes ]] || fail "the installed system did not answer (see the screenshot 3-first-boot)"
report=$(guest 120 '
    echo "edition: $(cat /usr/share/starhaven/edition) hardware: $(cat /usr/share/starhaven/hardware)"
    echo "tracks: $(bootc status 2>/dev/null | grep -m1 "image: " | tr -d " ")"
    echo "failed units: $(systemctl --failed --no-legend | wc -l)"; systemctl --failed --no-legend
    echo "first-boot setup: $(systemctl is-active omarchy-provision-owner)"
    echo "users: $(awk -F: "\$3>=1000 && \$3<60000" /etc/passwd | wc -l)"
    echo "live marker: $(ls /usr/share/starhaven/live 2>/dev/null | wc -l)"
    echo "channel: $(starhaven-channel current 2>/dev/null)"
    echo "version: $(. /usr/lib/os-release; echo "${VERSION_ID:-} / ${ID:-} / ${ID_LIKE:-}")"
    bootctl list --no-pager 2>/dev/null | grep -E "title:|version:|sort-key:" | cut -c1-110
    lsblk -o NAME,SIZE,FSTYPE | sed -n 1,8p')
printf '%s\n' "${report}"
guest 30 'systemctl poweroff' > /dev/null 2>&1
sleep 8
stop

grep -qx "tracks: image:${TARGET}" <<< "${report}" || fail "the installed system does not take its updates from ${TARGET}"
grep -qx "failed units: 0" <<< "${report}" || fail "failed units on the first boot"
grep -qx "first-boot setup: activating" <<< "${report}" || fail "the first-boot setup is not waiting on the screen"
grep -qx "users: 0" <<< "${report}" || fail "the installed system already has a user"
grep -qx "live marker: 0" <<< "${report}" || fail "the installed system contains the live system's files"
# An ISO for a channel (tag <variant>-dev, -testing, -stable): the system must say so itself.
case ${TARGET##*-} in
    dev|testing|stable)
        grep -qx "channel: ${TARGET##*-}" <<< "${report}" || fail "the installed system does not report the channel ${TARGET##*-}" ;;
esac
echo "ISO-TEST: ok"
