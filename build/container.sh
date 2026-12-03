#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Run a build command inside the Klevix build container.
#   build/container.sh make iso
#   build/container.sh bash
#
# The source tree is mounted read-write at /src; scratch work lives in the
# named volume "klevix-work" (a Linux filesystem, required by live-build and
# much faster than a Windows bind mount). Output appears in out/.

set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
image=${KLEVIX_BUILD_IMAGE:-klevix-build:trixie}

if [ "${KLEVIX_SKIP_IMAGE_BUILD:-0}" != 1 ]; then
    docker build --quiet -t "$image" "$root/build/container" >/dev/null
fi

tty_flags=()
[ -t 0 ] && [ -t 1 ] && tty_flags=(-it)

# Git Bash on Windows rewrites /src-style arguments into Windows paths.
export MSYS_NO_PATHCONV=1

env_flags=()
for var in SOURCE_DATE_EPOCH KLEVIX_GPG_PRIVATE_KEY KLEVIX_GPG_PASSPHRASE KLEVIX_DEBIAN_MIRROR KLEVIX_ALLOW_DEV_SIGNATURE GH_TOKEN KLEVIX_GIT_NAME KLEVIX_GIT_EMAIL; do
    [ -n "${!var:-}" ] && env_flags+=(-e "$var")
done

exec docker run --rm "${tty_flags[@]}" \
    --privileged \
    -v "$root:/src" \
    -v klevix-work:/var/tmp/klevix-build \
    "${env_flags[@]}" \
    -w /src \
    "$image" "$@"
