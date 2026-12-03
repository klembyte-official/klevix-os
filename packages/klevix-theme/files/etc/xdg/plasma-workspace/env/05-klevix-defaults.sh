# SPDX-License-Identifier: GPL-3.0-or-later
# shellcheck shell=sh
# Klevix desktop defaults (colours, fonts, shortcuts, notifications, power):
# read before the distribution's /etc/xdg, and before ~/.config is consulted
# for anything the user has not changed. Kept in their own directory so they
# never collide with files other packages ship in /etc/xdg.
XDG_CONFIG_DIRS="/usr/share/klevix/xdg:${XDG_CONFIG_DIRS:-/etc/xdg}"
export XDG_CONFIG_DIRS
