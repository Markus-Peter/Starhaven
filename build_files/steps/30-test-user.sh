#!/usr/bin/env bash
# PROTOTYPE ONLY: a console test user so the image can be logged into in a VM.
#   user: starhaven   password: starhaven   (wheel, sudo)
# SSH password login is disabled (system_files/etc/ssh/sshd_config.d/), so this
# password only works on the local console. Remove this step before any release;
# the installer will create the real user.
set -xeuo pipefail

useradd --no-create-home --home-dir /var/home/starhaven \
        --groups wheel --shell /bin/bash starhaven
echo 'starhaven:starhaven' | chpasswd
# The home directory itself is created at boot from /etc/skel (tmpfiles.d).
