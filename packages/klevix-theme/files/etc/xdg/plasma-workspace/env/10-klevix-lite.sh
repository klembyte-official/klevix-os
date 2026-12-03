# SPDX-License-Identifier: GPL-3.0-or-later
# shellcheck shell=sh
# Lite mode (chosen in the installer, or `klevix theme --lite on`): read the
# lite defaults first, which turn off blur and animations.
if [ -e /etc/klevix/lite ]; then
    XDG_CONFIG_DIRS="/usr/share/klevix/lite/xdg:${XDG_CONFIG_DIRS:-/etc/xdg}"
    export XDG_CONFIG_DIRS
fi
