# Starhaven - stage 1 prototype: a minimal, bootable Arch Linux bootc image.
# No desktop yet. Goal: boot in a VM, log in, `bootc upgrade` / `bootc rollback`.
#
# Construction follows bootcrew/mono's arch image (see build_files/versions.env
# for the exact revision it was taken from). Versions live in versions.env.

ARG ARCH_BASE=docker.io/archlinux/archlinux:latest

FROM scratch AS ctx
COPY build_files/ /build_files
COPY system_files/ /system_files

# --- Stage 1: build bootc from source (Arch has no bootc package in the repos) ---
FROM ${ARCH_BASE} AS bootc-builder
RUN pacman -Syu --noconfirm make git rust go-md2man ostree glibc pkgconf
WORKDIR /home/build
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    /ctx/build_files/build-bootc.sh

# --- Stage 2: the OS image ---
FROM ${ARCH_BASE} AS system
COPY --from=bootc-builder /output /
RUN --mount=type=tmpfs,dst=/tmp --mount=type=tmpfs,dst=/root \
    --mount=type=bind,from=ctx,source=/,target=/ctx \
    /ctx/build_files/build.sh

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
      org.opencontainers.image.description="Starhaven prototype: immutable Arch Linux (bootc). Stage 1, no desktop." \
      org.opencontainers.image.source="https://github.com/Markus-Peter/Starhaven"

RUN bootc container lint --no-truncate
