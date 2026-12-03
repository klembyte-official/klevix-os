# SPDX-License-Identifier: GPL-3.0-or-later
# shellcheck shell=sh
# Klevix desktop defaults (colours, fonts, shortcuts, notifications, power):
# read before the distribution's /etc/xdg, and before ~/.config is consulted
# for anything the user has not changed. Kept in their own directory so they
# never collide with files other packages ship in /etc/xdg.
XDG_CONFIG_DIRS="/usr/share/klevix/xdg:${XDG_CONFIG_DIRS:-/etc/xdg}"
export XDG_CONFIG_DIRS

# Klevix versions of a few application entries (KDE System Settings appears
# as "Advanced Settings"), found before the distribution's own.
XDG_DATA_DIRS="/usr/share/klevix/data:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
export XDG_DATA_DIRS
