// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Accessibility: text size, contrast, zoom and the KDE accessibility page.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    title: "Accessibility"
    subtitle: "Make Klevix easier to see, hear and use"
    headerActions: SettingsSearch {}

    PageIntro {
        iconName: "preferences-desktop-accessibility-symbolic"
        title: "Use Klevix your way"
        text: "Sticky and slow keys, a screen reader, visual bells, and keyboard control of the mouse pointer."
        actionText: "Open accessibility settings"
        onAction: Desktop.openSettings("kcm_access")
    }

    SectionLabel { text: "Vision" }

    RowGroup {
        KcmRow {
            module: "kcm_fonts"
            title: "Text size"
            description: "Make text bigger everywhere. To make everything bigger, change the display scale."
            iconName: "format-font-size-more-symbolic"
        }
        KcmRow {
            module: "kcm_kscreen"
            title: "Display scale"
            description: "Make text, apps and the panel bigger together"
            iconName: "zoom-in-symbolic"
        }
        KcmRow {
            module: "kcm_colors"
            title: "High contrast"
            description: "Klevix Dark and Light are designed for clear contrast. For even more, pick a high contrast colour scheme here."
            iconName: "contrast-symbolic"
        }
        KcmRow {
            module: "kcm_kwin_effects"
            title: "Zoom and magnifier"
            description: "Magnify the screen, or the part under the pointer"
            iconName: "zoom-fit-best-symbolic"
            last: true
        }
    }

    SectionLabel { text: "Motion and input" }

    RowGroup {
        SettingRow {
            clickable: true
            title: "Reduce motion"
            description: "Lite mode turns off animations and transparency"
            iconName: "speedometer-symbolic"
            onClicked: Router.open("appearance")
        }
        KcmRow {
            module: "kcm_access"
            title: "Keyboard and screen reader"
            description: "Sticky keys, slow keys, bounce keys and the screen reader"
            iconName: "input-keyboard-symbolic"
            last: true
        }
    }
}
