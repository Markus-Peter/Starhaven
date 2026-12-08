#!/usr/bin/env bash
# Build bootc from source into /output (copied into the OS image).
# Arch has no libselinux, so bootc is built without the SELinux feature.
set -xeuo pipefail

# shellcheck disable=SC1091
source /ctx/build_files/versions.env

git clone --depth 1 --branch "${BOOTC_VERSION}" https://github.com/bootc-dev/bootc.git .

# Release profile keeps debug info for split debuginfo packages, which we don't build.
export CARGO_PROFILE_RELEASE_DEBUG=false

make bin CARGO_OPTIONS="--no-default-features --features install-to-disk" \
    install-all DESTDIR=/output DISABLE_DOCS=1
