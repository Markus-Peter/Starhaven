# Starhaven - prototype: immutable Arch Linux (bootc) with the Omarchy desktop.
#
#   bootstrap     a throw-away Arch container fills an empty root with `base`
#                 from Omarchy's stable channel (build_files/pacman/repos.conf)
#   stable-base   that root, and nothing else
#   bootc-builder bootc built from source against it (Arch has no bootc package)
#   system        the OS image: build_files/steps/NN-*.sh in order
#
# Pinned inputs: build_files/versions.env. Package lists: build_files/packages/.
# Apps: apps/apps.tsv -> build_files/generated/<edition>/ (tools/apps.py).
# bootc construction after bootcrew/mono.

ARG ARCH_TOOL_IMAGE=docker.io/archlinux/archlinux:latest

FROM scratch AS ctx
COPY build_files/ /build_files
COPY system_files/ /system_files

FROM ${ARCH_TOOL_IMAGE} AS bootstrap
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    bash /ctx/build_files/bootstrap.sh

FROM scratch AS stable-base
COPY --from=bootstrap /newroot /
# The bootstrap ran without package hooks; these two are needed before pacman
# can download anything (system users, CA certificates).
RUN systemd-sysusers && update-ca-trust

# The pacman keyring is a tmpfs in every step that uses pacman (build_files/pacman-keys.sh).
FROM stable-base AS bootc-builder
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=tmpfs,dst=/etc/pacman.d/gnupg \
    bash /ctx/build_files/pacman-keys.sh && \
    pacman -Sy --noconfirm make git rust go-md2man ostree glibc pkgconf
WORKDIR /home/build
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    /ctx/build_files/build-bootc.sh

FROM stable-base AS system
# Edition: which apps of apps/apps.tsv are in the image (build_files/generated/<edition>/).
ARG EDITION=dx
# Hardware spin: all (any machine) or tuxedo (build_files/hardware/<name>.sh).
ARG HARDWARE=all
# Date version, e.g. 2026.12.11 (CI sets it; empty = today's date).
ARG IMAGE_VERSION=""
COPY --from=bootc-builder /output /
RUN --mount=type=tmpfs,dst=/tmp --mount=type=tmpfs,dst=/root \
    --mount=type=tmpfs,dst=/etc/pacman.d/gnupg \
    --mount=type=bind,from=ctx,source=/,target=/ctx \
    EDITION=${EDITION} HARDWARE=${HARDWARE} IMAGE_VERSION=${IMAGE_VERSION} /ctx/build_files/build.sh

# Final filesystem layout in its own RUN: it replaces /root with a symlink,
# so /root must not be a tmpfs mount here.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    bash /ctx/build_files/bootc-rootfs.sh

# /etc/hostname is bind-mounted during RUN (writes are lost), so it is copied here.
# Only a default: a hostname set on the installed system survives updates (/etc merge).
COPY system_files/etc/hostname /etc/hostname

LABEL containers.bootc=1 \
      ostree.bootable=1 \
      org.opencontainers.image.title="starhaven" \
      org.opencontainers.image.description="Starhaven: immutable Arch Linux (bootc) with the Omarchy desktop." \
      org.opencontainers.image.source="https://github.com/Markus-Peter/Starhaven" \
      org.opencontainers.image.version="${IMAGE_VERSION}" \
      io.github.markus-peter.starhaven.edition="${EDITION}" \
      io.github.markus-peter.starhaven.hardware="${HARDWARE}"

RUN bootc container lint --no-truncate
