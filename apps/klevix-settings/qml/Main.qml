// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Klevix Settings: the everyday settings in one place. Each page loads only
// when it is opened; details open in KDE System Settings.

import QtQuick
import org.klevix.ui

AppWindow {
    id: window

    title: "Settings"
    pageKeys: Router.pages.map(p => p.key)
    currentPage: "system"

    onCurrentPageChanged: {
        if (shell.current !== currentPage && Router.pageEntry(currentPage))
            shell.current = currentPage
    }

    Connections {
        target: Router
        function onOpen(key) { window.currentPage = key }
    }

    Shortcut {
        sequences: [StandardKey.Find]
        onActivated: Router.focusSearch()
    }

    Component.onCompleted: Router.refreshUpdates()

    SidebarShell {
        id: shell
        anchors.fill: parent
        focus: true
        appName: "Settings"
        appSubtitle: "Klevix " + Desktop.version
        current: window.currentPage
        onNavigated: key => window.currentPage = key
        pages: Router.pages.map(p => ({
            key: p.key,
            label: p.label,
            icon: p.icon,
            source: Qt.resolvedUrl(p.file),
            bottom: !!p.bottom,
            badge: p.key === "updates" && Router.pendingUpdates > 0 ? String(Router.pendingUpdates) : ""
        }))
    }
}
