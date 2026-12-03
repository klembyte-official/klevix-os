// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The column headers of the list view: click to sort (again to reverse),
// drag the edge of Name to resize it.

import QtQuick
import org.klevix.ui

Rectangle {
    id: header

    property Item tab
    readonly property bool showFolder: !!tab && (tab.isTrash || tab.model.searchMode)

    height: 34
    color: Theme.lite ? Theme.background : Theme.wash(Theme.background, 0.96)
    z: 3

    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        height: 1
        color: Theme.line
    }

    component HeaderColumn: Item {
        id: col
        property string label
        property string key
        property bool alignRight: false
        readonly property bool sorted: key.length > 0 && Prefs.sortKey === key
        height: parent ? parent.height : 34
        Text {
            id: text
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: col.alignRight ? undefined : parent.left
            anchors.right: col.alignRight ? parent.right : undefined
            anchors.rightMargin: col.alignRight ? 18 : 0
            text: col.label
            color: col.sorted ? Theme.text : Theme.textMuted
            font.pixelSize: Theme.textSmall + 1
            font.weight: Font.DemiBold
        }
        KIcon {
            visible: col.sorted
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: col.alignRight ? undefined : text.right
            anchors.right: col.alignRight ? parent.right : undefined
            anchors.leftMargin: 4
            name: Prefs.sortDescending ? "go-down-symbolic" : "go-up-symbolic"
            size: 12
            color: Theme.textMuted
        }
        MouseArea {
            anchors.fill: parent
            enabled: col.key.length > 0
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (Prefs.sortKey === col.key) Prefs.sortDescending = !Prefs.sortDescending
                else { Prefs.sortKey = col.key; Prefs.sortDescending = col.key === "modified" || col.key === "size" }
            }
        }
    }

    Row {
        anchors.fill: parent
        anchors.leftMargin: 14
        HeaderColumn {
            width: Prefs.nameColumn
            label: "Name"
            key: "name"
            Rectangle {
                width: 1
                height: 16
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.lineStrong
            }
            MouseArea {
                width: 12
                height: parent.height
                anchors.right: parent.right
                cursorShape: Qt.SplitHCursor
                property real startX: 0
                property int startWidth: 0
                onPressed: event => { startX = mapToItem(header, event.x, 0).x; startWidth = Prefs.nameColumn }
                onPositionChanged: event => {
                    const dx = mapToItem(header, event.x, 0).x - startX
                    Prefs.nameColumn = Math.max(160, Math.min(900, startWidth + dx))
                }
            }
        }
        HeaderColumn {
            width: 170
            label: header.tab && header.tab.isTrash ? "Deleted" : "Modified"
            key: header.tab && header.tab.isTrash ? "" : "modified"
        }
        HeaderColumn {
            width: header.showFolder ? Math.max(160, header.width - Prefs.nameColumn - 170 - 110 - 30) : 170
            label: header.tab && header.tab.isTrash ? "Original location" : header.showFolder ? "Folder" : "Type"
            key: header.showFolder ? "" : "type"
        }
        HeaderColumn {
            width: 96
            label: "Size"
            key: "size"
            alignRight: true
        }
    }
}
