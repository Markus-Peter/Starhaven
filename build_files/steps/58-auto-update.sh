#!/usr/bin/env bash
# Updates download in the background and start with the next reboot the user
# chooses (like Gladsheim). bootc's own bootc-fetch-apply-updates.timer reboots
# on its own and stays off.
set -xeuo pipefail

systemctl disable bootc-fetch-apply-updates.timer || true
if systemctl is-enabled bootc-fetch-apply-updates.timer; then exit 1; fi
test -x /usr/lib/starhaven/auto-update
systemctl enable starhaven-auto-update.timer
