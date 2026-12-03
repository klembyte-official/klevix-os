// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Apps: default and startup apps, app permissions, and the way to new apps
// (the Klevix Center store).

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    id: page

    title: "Apps"
    subtitle: "Default apps, startup apps and permissions"
    headerActions: SettingsSearch {}

    // The Flatpak permissions page exists only with Flatpak support installed.
    readonly property bool hasFlatpakPage: Desktop.fileExists("/usr/share/applications/kcm_flatpak.desktop")
                                           || Desktop.fileExists("/usr/lib/x86_64-linux-gnu/qt6/plugins/plasma/kcms/systemsettings/kcm_flatpak.so")
                                           || Desktop.fileExists("/usr/lib/aarch64-linux-gnu/qt6/plugins/plasma/kcms/systemsettings/kcm_flatpak.so")

    PageIntro {
        iconName: "view-app-grid-symbolic"
        title: "Get more apps"
        text: "Browse, install and update apps in Klevix Center."
        actionText: "Open the store"
        onAction: {
            if (!Desktop.startDetached("klevix-center", ["--page", "store"]))
                Notifier.show("Klevix Center isn't installed.", "bad")
        }
    }

    RowGroup {
        KcmRow {
            module: "kcm_componentchooser"
            title: "Default apps"
            description: "The web browser, email app, file manager and more that open things for you"
            iconName: "emblem-favorite-symbolic"
        }
        KcmRow {
            module: "kcm_filetypes"
            title: "File types"
            description: "Which app opens each kind of file"
            iconName: "document-properties-symbolic"
        }
        KcmRow {
            module: "kcm_autostart"
            title: "Startup apps"
            description: "Apps that start when you sign in. Fewer means a faster start."
            iconName: "system-run-symbolic"
            last: !page.hasFlatpakPage
        }
        KcmRow {
            visible: page.hasFlatpakPage
            module: "kcm_flatpak"
            title: "App permissions"
            description: "What each app may reach: files, camera, microphone, network"
            iconName: "preferences-security-symbolic"
            last: true
        }
    }
}
