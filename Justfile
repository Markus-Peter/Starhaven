# Local use on the Bluefin/TUXEDO host. CI does the same in .github/workflows/build.yml.

image := "localhost/starhaven:latest"

# Build the image locally (needs rootful podman for the disk step later)
build:
    sudo podman build -t {{ image }} .

# Create output/starhaven.qcow2 from the locally built image (UEFI + systemd-boot)
disk:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p output
    rm -f output/disk.raw
    fallocate -l 20G output/disk.raw
    sudo podman run --rm --privileged --pid=host \
        -v /var/lib/containers:/var/lib/containers -v /dev:/dev -v "$PWD/output:/data" \
        {{ image }} bootc install to-disk --composefs-backend --via-loopback /data/disk.raw \
        --filesystem ext4 --wipe --bootloader systemd
    qemu-img convert -O qcow2 output/disk.raw output/starhaven.qcow2
    rm output/disk.raw

# Import a qcow2 as a VM: UEFI without Secure Boot. Turn 3D on in virt-manager for the desktop
# (Display Spice: Listen type None + OpenGL; Video Virtio: 3D acceleration). (default: output/starhaven.qcow2) as a UEFI VM in virt-manager
vm disk="output/starhaven.qcow2":
    virt-install --connect qemu:///system --name starhaven-proto --memory 4096 --vcpus 4 \
        --disk "path=$(realpath {{ disk }}),bus=virtio" --import \
        --boot uefi,firmware.feature0.name=secure-boot,firmware.feature0.enabled=no,firmware.feature1.name=enrolled-keys,firmware.feature1.enabled=no \
        --graphics spice,gl.enable=no --video virtio \
        --os-variant archlinux --network default --noautoconsole

# Try the installer ISO in a new VM with an empty disk (UEFI without Secure Boot).
# The installer's restart stops the VM; start it again in virt-manager and it boots from the disk.
# Copy the ISO to /var/lib/libvirt/images first so that the VM may read it.
vm-iso iso="/var/lib/libvirt/images/starhaven-mini.iso" name="starhaven" size="40":
    virt-install --connect qemu:///system --name {{ name }} --memory 8192 --vcpus 4 \
        --disk "size={{ size }},bus=virtio" --cdrom "$(realpath {{ iso }})" \
        --boot uefi,firmware.feature0.name=secure-boot,firmware.feature0.enabled=no,firmware.feature1.name=enrolled-keys,firmware.feature1.enabled=no \
        --graphics spice,gl.enable=no --video virtio \
        --os-variant archlinux --network default --noautoconsole
