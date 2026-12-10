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
echo "Starhaven edition: ${EDITION}, hardware: ${HARDWARE}"

for step in /ctx/build_files/steps/[0-9][0-9]-*.sh; do
    echo "::group::==> $(basename "${step}")"
    bash "${step}"
    echo "::endgroup::"
done
