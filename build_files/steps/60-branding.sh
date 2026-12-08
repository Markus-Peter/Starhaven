#!/usr/bin/env bash
# Identity. Runs after Omarchy, whose settings package replaces /etc/os-release
# with its own. NAME and ID stay Arch's so tools keep working.
set -xeuo pipefail

sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="Starhaven (prototype, based on Arch Linux and Omarchy)"/' /usr/lib/os-release
rm -f /etc/os-release
ln -s ../usr/lib/os-release /etc/os-release
grep -q '^PRETTY_NAME="Starhaven' /etc/os-release
grep -q '^ID=arch' /etc/os-release
