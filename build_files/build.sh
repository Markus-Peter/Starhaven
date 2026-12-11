#!/usr/bin/env bash
# Runs build_files/steps/*.sh in order. One step = one concern.
set -euo pipefail

export EDITION=${EDITION:-dx}
test -d "/ctx/build_files/generated/${EDITION}"
export HARDWARE=${HARDWARE:-all}
case "${HARDWARE}" in
    all|tuxedo) ;;
    *) echo "unknown HARDWARE '${HARDWARE}' (all, tuxedo)" >&2; exit 1 ;;
esac
# The variant is the name the image is published under: mini, dx, tuxedo-dx.
if [[ ${HARDWARE} == all ]]; then
    export VARIANT=${EDITION}
else
    export VARIANT=${HARDWARE}-${EDITION}
fi
# Date version YY.MM.DD (CI passes it, with .1, .2 for further builds of a day).
IMAGE_VERSION=${IMAGE_VERSION:-}
export IMAGE_VERSION=${IMAGE_VERSION:-$(date -u +%y.%m.%d)}
if [[ ! ${IMAGE_VERSION} =~ ^[0-9]{2}\.[0-9]{2}\.[0-9]{2}(\.[0-9]+)?$ ]]; then
    echo "IMAGE_VERSION '${IMAGE_VERSION}' is not a date version like 26.12.11 or 26.12.11.1" >&2
    exit 1
fi
echo "Starhaven ${IMAGE_VERSION}: edition ${EDITION}, hardware ${HARDWARE}, variant ${VARIANT}"

for step in /ctx/build_files/steps/[0-9][0-9]-*.sh; do
    echo "::group::==> $(basename "${step}")"
    bash "${step}"
    echo "::endgroup::"
done
