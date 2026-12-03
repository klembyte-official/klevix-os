// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// "12 items, 2 selected (3.4 MB)" and the free space of the drive.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Item {
    id: status

    property Item tab
    // Re-read the free space after every file operation and on every folder.
    property var space: ({})
    function refreshSpace() { space = tab ? Places.space(tab.path) : ({}) }

    implicitHeight: 32
    onTabChanged: refreshSpace()
    Connections {
        target: status.tab
        function onPathChanged() { status.refreshSpace() }
    }
    Connections {
        target: FileOperations
        function onBusyChanged() { if (!FileOperations.busy) status.refreshSpace() }
    }

    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Theme.line
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 10

        Spinner {
            visible: !!status.tab && status.tab.model.searching
            size: 12
        }
        Text {
            readonly property var m: status.tab ? status.tab.model : null
            text: {
                if (!m) return ""
                const n = m.count
                let s = m.searchMode ? (n === 1 ? "1 result" : n + " results") + (m.searching ? " so far" : "")
                                     : (n === 1 ? "1 item" : n + " items")
                if (m.selectedCount > 0) {
                    s += "   ·   " + m.selectedCount + " selected"
                    if (m.selectedSize > 0) s += " (" + Explorer.formatBytes(m.selectedSize) + (m.selectionHasFolders ? " + folders" : "") + ")"
                }
                return s
            }
            color: Theme.textMuted
            font.pixelSize: Theme.textSmall + 1
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
        Text {
            visible: status.space.total > 0
            text: Explorer.formatBytes(status.space.free) + " free of " + Explorer.formatBytes(status.space.total)
            color: Theme.textMuted
            font.pixelSize: Theme.textSmall + 1
        }
        Bar {
            visible: status.space.total > 0
            implicitWidth: 90
            implicitHeight: 5
            value: status.space.total > 0 ? 1 - status.space.free / status.space.total : 0
        }
    }
}
