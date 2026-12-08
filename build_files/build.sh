#!/usr/bin/env bash
# Runs build_files/steps/*.sh in order. One step = one concern.
set -euo pipefail

for step in /ctx/build_files/steps/[0-9][0-9]-*.sh; do
    echo "::group::==> $(basename "${step}")"
    bash "${step}"
    echo "::endgroup::"
done
