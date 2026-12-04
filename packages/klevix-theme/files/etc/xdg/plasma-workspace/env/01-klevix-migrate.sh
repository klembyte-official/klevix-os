# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
# shellcheck shell=sh
#
# One-time desktop migration per user, sourced by startplasma before KWin and
# plasmashell start (keep it POSIX sh, quiet and fast: the usual case is one
# read of the stamp file).
#
# The Klevix layout and defaults only apply to configuration that does not
# exist yet, so a user who logged in before (stock Plasma, or an older Klevix
# layout) would keep the old panel and look forever. When
# ~/.local/state/klevix/desktop-version is missing or lower than
# KLEVIX_DESKTOP_MIGRATION below, this:
#   1. moves the panel and desktop layout (plasma-org.kde.plasma.desktop-appletsrc,
#      plasmashellrc) and ~/.config/kdedefaults (look-and-feel defaults that
#      would shadow the Klevix ones) to ~/.local/state/klevix/backup-<n>/,
#      so plasmashell builds the Klevix layout from the look-and-feel package;
#   2. removes from kdeglobals, kwinrc, plasmarc, ksplashrc and kcminputrc only
#      the keys the Klevix defaults set (colour scheme and colours, accent,
#      look-and-feel, widget style, icon theme, fonts, window decoration,
#      Plasma style, splash, cursor), after copying each file to the backup.
#      Everything else (keyboard layouts, shortcuts, ...) stays;
#   3. writes the new version to the stamp.
# A user without a desktop layout yet (first login) only gets the stamp.
# Raise KLEVIX_DESKTOP_MIGRATION when a new default layout must reach everyone.
#
# Later versions only make small changes to a layout migrated before, so the
# user's own panel, accent and colour choices stay:
#   2. Klevix Explorer replaces Dolphin: pinned launchers point to it and
#      Dolphin's Meta+E shortcut is dropped (the Klevix default gives Meta+E to
#      Klevix Explorer). The changed files are copied to backup-2 first.
#   3. The Klevix splash after signing in: a splash engine or theme the user's
#      configuration or kdedefaults carries (KDE's) is dropped, so the Klevix
#      default applies. The changed files are copied to backup-3 first.
#   4. Remote desktop set up before the Klevix KRdp (sign-in with the user's
#      own password): its separate accounts are dropped (backup-4) and KRdp
#      may control the desktop without a prompt on the computer's screen.

klevix_desktop_strip() {
    # stdin: a KDE config file; $1: "group key|key;group key;..." (anchored
    # regular expressions; key "*" drops the whole group). stdout: the rest.
    awk -v rules="$1" '
        BEGIN { n = split(rules, r, ";"); for (i = 1; i <= n; i++) { split(r[i], f, " "); g[i] = f[1]; k[i] = f[2] } }
        /^\[.*\]$/ {
            group = substr($0, 2, length($0) - 2); drop = 0
            for (i = 1; i <= n; i++) if (k[i] == "*" && group ~ ("^(" g[i] ")$")) drop = 1
            if (!drop) print
            next
        }
        drop { next }
        /=/ {
            key = $0; sub(/=.*/, "", key); sub(/\[\$[a-z]+\]$/, "", key); sub(/[ \t]+$/, "", key)
            for (i = 1; i <= n; i++) if (k[i] != "*" && group ~ ("^(" g[i] ")$") && key ~ ("^(" k[i] ")$")) next
        }
        { print }
    '
}

klevix_desktop_migrate() {
    KLEVIX_DESKTOP_MIGRATION=4
    kdm_config=${XDG_CONFIG_HOME:-$HOME/.config}
    kdm_state=${XDG_STATE_HOME:-$HOME/.local/state}/klevix
    kdm_have=0
    if [ -r "$kdm_state/desktop-version" ]; then
        read -r kdm_have <"$kdm_state/desktop-version" || true
    fi
    case $kdm_have in '' | *[!0-9]*) kdm_have=0 ;; esac
    [ "$kdm_have" -ge "$KLEVIX_DESKTOP_MIGRATION" ] && return 0
    mkdir -p "$kdm_state" || return 0
    # Stamp first: if it cannot be written, change nothing (otherwise every
    # sign-in would migrate again). The migration runs at most once.
    printf '%s\n' "$KLEVIX_DESKTOP_MIGRATION" >"$kdm_state/desktop-version.new" &&
        mv -f "$kdm_state/desktop-version.new" "$kdm_state/desktop-version" || return 0

    if [ "$kdm_have" -lt 1 ] && [ -e "$kdm_config/plasma-org.kde.plasma.desktop-appletsrc" ]; then
        kdm_backup=$kdm_state/backup-$KLEVIX_DESKTOP_MIGRATION
        mkdir -p "$kdm_backup" || return 0
        for kdm_file in plasma-org.kde.plasma.desktop-appletsrc plasmashellrc kdedefaults; do
            # Never replace an earlier backup: the user's own settings stay safe.
            if [ -e "$kdm_config/$kdm_file" ] && [ ! -e "$kdm_backup/$kdm_file" ]; then
                mv "$kdm_config/$kdm_file" "$kdm_backup/$kdm_file" || return 0
            fi
        done
        for kdm_file in kdeglobals kwinrc plasmarc ksplashrc kcminputrc; do
            [ -f "$kdm_config/$kdm_file" ] || continue
            case $kdm_file in
                kdeglobals) kdm_rules="General ColorScheme|AccentColor|LastUsedCustomAccentColor|accentColorFromWallpaper|font|menuFont|toolBarFont|smallestReadableFont|fixed|widgetStyle;WM activeFont|activeBackground|activeBlend|activeForeground|inactiveBackground|inactiveBlend|inactiveForeground|frame|inactiveFrame;Icons Theme;KDE LookAndFeelPackage|widgetStyle|ColorScheme;Colors:.* *;ColorEffects:.* *" ;;
                kwinrc) kdm_rules="org.kde.kdecoration2 library|theme|BorderSize|BorderSizeAuto" ;;
                plasmarc) kdm_rules="Theme name" ;;
                ksplashrc) kdm_rules="KSplash Engine|Theme" ;;
                kcminputrc) kdm_rules="Mouse cursorTheme|cursorSize" ;;
            esac
            [ -e "$kdm_backup/$kdm_file" ] && continue
            cp -p "$kdm_config/$kdm_file" "$kdm_backup/$kdm_file" || continue
            klevix_desktop_strip "$kdm_rules" <"$kdm_backup/$kdm_file" >"$kdm_config/$kdm_file.klevix-new" &&
                mv -f "$kdm_config/$kdm_file.klevix-new" "$kdm_config/$kdm_file"
        done
    fi

    # 2: Klevix Explorer instead of Dolphin.
    if [ "$kdm_have" -lt 2 ]; then
        kdm_backup=$kdm_state/backup-2
        kdm_file=plasma-org.kde.plasma.desktop-appletsrc
        if [ -f "$kdm_config/$kdm_file" ] && [ ! -e "$kdm_backup/$kdm_file" ] &&
            grep -q 'org\.kde\.dolphin\.desktop' "$kdm_config/$kdm_file"; then
            mkdir -p "$kdm_backup" && cp -p "$kdm_config/$kdm_file" "$kdm_backup/$kdm_file" &&
                sed 's/applications:org\.kde\.dolphin\.desktop/applications:org.klevix.explorer.desktop/g' \
                    "$kdm_backup/$kdm_file" >"$kdm_config/$kdm_file.klevix-new" &&
                mv -f "$kdm_config/$kdm_file.klevix-new" "$kdm_config/$kdm_file"
        fi
        kdm_file=kglobalshortcutsrc
        if [ -f "$kdm_config/$kdm_file" ] && [ ! -e "$kdm_backup/$kdm_file" ] &&
            grep -q 'org\.kde\.dolphin\.desktop' "$kdm_config/$kdm_file"; then
            mkdir -p "$kdm_backup" && cp -p "$kdm_config/$kdm_file" "$kdm_backup/$kdm_file" &&
                klevix_desktop_strip "services..org.kde.dolphin.desktop *" \
                    <"$kdm_backup/$kdm_file" >"$kdm_config/$kdm_file.klevix-new" &&
                mv -f "$kdm_config/$kdm_file.klevix-new" "$kdm_config/$kdm_file"
        fi
    fi

    # 3: the Klevix splash.
    if [ "$kdm_have" -lt 3 ]; then
        kdm_backup=$kdm_state/backup-3
        for kdm_file in ksplashrc kdedefaults/ksplashrc; do
            if [ ! -f "$kdm_config/$kdm_file" ] || [ -e "$kdm_backup/$kdm_file" ] ||
                ! grep -Eq '^(Engine|Theme)=' "$kdm_config/$kdm_file"; then
                continue
            fi
            mkdir -p "$(dirname "$kdm_backup/$kdm_file")" &&
                cp -p "$kdm_config/$kdm_file" "$kdm_backup/$kdm_file" &&
                klevix_desktop_strip "KSplash Engine|Theme" \
                    <"$kdm_backup/$kdm_file" >"$kdm_config/$kdm_file.klevix-new" &&
                mv -f "$kdm_config/$kdm_file.klevix-new" "$kdm_config/$kdm_file"
        done
    fi

    # 4: remote desktop turned on before the Klevix KRdp. Sign-in is now the
    # user's own password (no separate accounts, so KRdp never opens the
    # keyring), and KRdp may control the desktop without asking on screen,
    # as `klevix remote-desktop on` sets it up.
    kdm_file=krdpserverrc
    if [ "$kdm_have" -lt 4 ] && [ -f "$kdm_config/$kdm_file" ] &&
        grep -q '^Autostart=true' "$kdm_config/$kdm_file"; then
        kdm_backup=$kdm_state/backup-4
        if [ ! -e "$kdm_backup/$kdm_file" ] && grep -q '^Users=' "$kdm_config/$kdm_file"; then
            mkdir -p "$kdm_backup" && cp -p "$kdm_config/$kdm_file" "$kdm_backup/$kdm_file" &&
                klevix_desktop_strip "General Users" \
                    <"$kdm_backup/$kdm_file" >"$kdm_config/$kdm_file.klevix-new" &&
                mv -f "$kdm_config/$kdm_file.klevix-new" "$kdm_config/$kdm_file"
        fi
        if command -v flatpak >/dev/null 2>&1; then
            timeout 5 flatpak permission-set kde-authorized remote-desktop org.kde.krdpserver yes || true
        fi
    fi
}

klevix_desktop_migrate >/dev/null 2>&1 || true
unset -f klevix_desktop_migrate klevix_desktop_strip
unset KLEVIX_DESKTOP_MIGRATION kdm_config kdm_state kdm_have kdm_backup kdm_file kdm_rules
