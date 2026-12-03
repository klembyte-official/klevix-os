# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Build environment for Klevix: Debian packages, the apt repository and the ISO.
# The same image runs in CI and on developer machines (Linux, WSL2, Docker Desktop).

FROM debian:trixie-slim

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      apt-utils \
      binutils \
      build-essential \
      ca-certificates \
      cpio \
      curl \
      debhelper \
      debootstrap \
      devscripts \
      dosfstools \
      dpkg-dev \
      fakeroot \
      file \
      fontconfig \
      fonts-inter \
      gh \
      librsvg2-bin \
      git \
      gnupg \
      grub-efi-amd64-bin \
      grub-pc-bin \
      live-build \
      make \
      mtools \
      python3 \
      rsync \
      squashfs-tools \
      xorriso \
      xz-utils \
      zstd \
 && rm -rf /var/lib/apt/lists/*

# Git refuses to read repositories owned by another uid (bind mounts from the host).
RUN git config --system --add safe.directory '*'

WORKDIR /src
