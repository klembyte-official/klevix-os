#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Build one of the Klevix apps and save a screenshot of every page, rendered
# offscreen (no display needed). Runs inside a Debian trixie container with
# the Qt 6 build dependencies (see packages/klevix-apps/debian/control).
#   tools/app-shots.sh klevix-center out/shots [dark|light]
set -euo pipefail

app=$1
dest=$2
mode=${3:-dark}
build=${KLEVIX_APP_BUILD:-/tmp/klevix-apps-build}
root=$(cd "$(dirname "$0")/.." && pwd)

cmake -S "$root/apps" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DKLEVIX_APPS="$app" -Wno-dev >/dev/null
cmake --build "$build" --target "$app"

# A throwaway home with the chosen colour scheme.
home=$(mktemp -d)
mkdir -p "$home/.config"
if [ "$mode" = light ]; then
    printf '[General]\nColorScheme=KlevixLight\n' >"$home/.config/kdeglobals"
fi
mkdir -p "$dest"
HOME=$home XDG_CONFIG_HOME=$home/.config QT_QPA_PLATFORM=offscreen \
    "$build/$app/$app" --screenshot "$dest" --screenshot-delay "${KLEVIX_SHOT_DELAY:-1200}"
rm -rf "$home"
ls "$dest"
