#!/usr/bin/env bash
# Hardware spin: what only one maker's machines need (drivers, control software).
# HARDWARE=all is the plain image; build_files/hardware/<name>.sh does the rest.
set -xeuo pipefail

install -d /usr/share/starhaven
printf '%s\n' "${HARDWARE}" > /usr/share/starhaven/hardware
printf '%s\n' "${VARIANT}" > /usr/share/starhaven/variant

if [[ ${HARDWARE} == all ]]; then
    echo "no hardware spin"
    exit 0
fi

test -f "/ctx/build_files/hardware/${HARDWARE}.sh"
bash "/ctx/build_files/hardware/${HARDWARE}.sh"
