#!/usr/bin/env bash
# Runs build_files/steps/*.sh in order. One step = one concern.
set -euo pipefail

export EDITION=${EDITION:-dx}
test -d "/ctx/build_files/generated/${EDITION}"
echo "Starhaven edition: ${EDITION}"

for step in /ctx/build_files/steps/[0-9][0-9]-*.sh; do
    echo "::group::==> $(basename "${step}")"
    bash "${step}"
    echo "::endgroup::"
done
