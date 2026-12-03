// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Klevix Center: the Klevix hub. Home, the store (Klevix store and Flathub),
// your apps, updates, performance and task manager, snapshots, your Klevix
// account and About.

import QtQuick
import org.klevix.ui

AppWindow {
    id: window

    title: "Klevix Center"
    pageKeys: ["home", "store", "library", "updates", "performance", "snapshots", "account", "about"]
    currentPage: "home"

    readonly property int updateCount: Math.max(0, CenterState.updatesPending) + CenterState.flatpakUpdates

    SidebarShell {
        id: shell
        anchors.fill: parent
        focus: true
        appName: "Klevix Center"
        appSubtitle: "Klevix " + Desktop.version
        current: window.currentPage
        onNavigated: key => window.currentPage = key
        pageProperties: ({ shell: shell })
        pages: [
            { key: "home", label: "Home", icon: "go-home-symbolic", source: Qt.resolvedUrl("HomePage.qml") },
            { key: "store", label: "Store", icon: "package-symbolic", source: Qt.resolvedUrl("StorePage.qml") },
            { key: "library", label: "Your apps", icon: "view-app-grid-symbolic", source: Qt.resolvedUrl("LibraryPage.qml"),
              badge: Object.keys(CenterState.storeFlags).length ? "!" : "" },
            { key: "updates", label: "Updates", icon: "system-software-update-symbolic", source: Qt.resolvedUrl("UpdatesPage.qml"),
              badge: window.updateCount > 0 ? String(window.updateCount) : "" },
            { key: "performance", label: "Performance", icon: "speedometer-symbolic", source: Qt.resolvedUrl("PerformancePage.qml") },
            { key: "snapshots", label: "Snapshots", icon: "document-revert-symbolic", source: Qt.resolvedUrl("SnapshotsPage.qml") },
            { key: "account", label: "Klevix account", icon: "user-identity-symbolic", source: Qt.resolvedUrl("AccountPage.qml"), bottom: true },
            { key: "about", label: "About", icon: "help-about-symbolic", source: Qt.resolvedUrl("AboutPage.qml"), bottom: true }
        ]

        sidebarFooter: Card {
            width: parent.width
            visible: CenterState.current !== null
            padding: 12
            implicitHeight: footerCol.implicitHeight + 24
            Column {
                id: footerCol
                width: parent.width
                spacing: 8
                Text {
                    width: parent.width
                    text: CenterState.currentStep
                    color: Theme.text
                    font.pixelSize: Theme.textSmall + 1
                    elide: Text.ElideRight
                }
                Bar {
                    width: parent.width
                    value: CenterState.currentProgress
                    indeterminate: CenterState.currentProgress < 0
                    tone: Theme.accent
                }
            }
        }
    }
}
