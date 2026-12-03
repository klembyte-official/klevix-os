// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Display: screens, scale and night light (KDE's pages hold the details).

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    title: "Display"
    subtitle: "Screens, resolution and night light"
    headerActions: SettingsSearch {}

    PageIntro {
        iconName: "monitor-symbolic"
        title: "Your screens"
        text: "Change the resolution, scale and refresh rate, or arrange several screens side by side."
        actionText: "Open display settings"
        onAction: Desktop.openSettings("kcm_kscreen")
    }

    RowGroup {
        KcmRow {
            module: "kcm_kscreen"
            title: "Resolution, scale and screens"
            description: "Make everything bigger or smaller, set the refresh rate, arrange screens"
            iconName: "preferences-desktop-display-randr-symbolic"
        }
        KcmRow {
            module: "kcm_nightlight"
            title: "Night light"
            description: "Warmer colours in the evening, easier on your eyes"
            iconName: "weather-clear-night-symbolic"
        }
        KcmRow {
            module: "kcm_screenlocker"
            title: "Screen lock"
            description: "When the screen locks, and the lock screen picture"
            iconName: "system-lock-screen-symbolic"
            last: true
        }
    }

    SectionLabel { text: "Related" }

    RowGroup {
        KcmRow {
            module: "kcm_wallpaper"
            title: "Wallpaper"
            description: "The picture on your desktop"
            iconName: "folder-pictures-symbolic"
        }
        SettingRow {
            clickable: true
            title: "Text size and accessibility"
            description: "Larger text, high contrast and zoom"
            iconName: "preferences-desktop-accessibility-symbolic"
            last: true
            onClicked: Router.open("accessibility")
        }
    }
}
