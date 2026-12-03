# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Shared helpers for the build scripts. Sourced, not executed.
# shellcheck shell=bash

KLEVIX_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
export KLEVIX_ROOT

# shellcheck source=build/version.env
. "$KLEVIX_ROOT/build/version.env"

# Output lands in out/ (visible on the host); scratch work in KLEVIX_WORK, which
# must be on a Linux filesystem: live-build cannot build a chroot on NTFS or 9p.
KLEVIX_OUT=${KLEVIX_OUT:-$KLEVIX_ROOT/out}
KLEVIX_WORK=${KLEVIX_WORK:-/var/tmp/klevix-build}
export KLEVIX_OUT KLEVIX_WORK

# Reproducible timestamps: the last commit, or now outside a git checkout.
if [ -z "${SOURCE_DATE_EPOCH:-}" ]; then
    SOURCE_DATE_EPOCH=$(git -C "$KLEVIX_ROOT" log -1 --format=%ct 2>/dev/null || date +%s)
fi
export SOURCE_DATE_EPOCH

KLEVIX_BUILD=$(date -u -d "@$SOURCE_DATE_EPOCH" +%y.%m)
export KLEVIX_BUILD

# Debian package versions cannot hold "-" in native packages; "~" sorts a
# pre-release before the final release (1.0~alpha1 < 1.0). The commit count
# makes every build of main newer than the last, so installed systems see it
# as an update: 1.0~alpha1+26.12.57.
KLEVIX_COMMITS=$(git -C "$KLEVIX_ROOT" rev-list --count HEAD 2>/dev/null || echo 0)
KLEVIX_DEB_VERSION="${KLEVIX_VERSION//-/\~}+${KLEVIX_BUILD}.${KLEVIX_COMMITS}"
export KLEVIX_DEB_VERSION

# File name stem used for every release artefact.
KLEVIX_STEM="klevix-${KLEVIX_VERSION}-${KLEVIX_BUILD}-amd64"
export KLEVIX_STEM

log() { printf '\033[1;38;2;255;122;47m==>\033[0m %s\n' "$*" >&2; }
die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

require_root() {
    [ "$(id -u)" -eq 0 ] || die "$1 needs root (run it through build/container.sh)"
}
