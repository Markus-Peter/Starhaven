#!/usr/bin/env bash
# Firewall: Omarchy's ufw, on. Incoming closed (Arch's ufw default), outgoing open.
# GUI: gufw. SSH stays closed; the CI boot test opens it via a kernel argument
# (starhaven-ci-ssh.service).
set -xeuo pipefail

grep -q '^DEFAULT_INPUT_POLICY="DROP"' /etc/default/ufw
sed -i 's/^ENABLED=.*/ENABLED=yes/' /etc/ufw/ufw.conf
grep -q '^ENABLED=yes' /etc/ufw/ufw.conf
systemctl enable ufw.service starhaven-ci-ssh.service
