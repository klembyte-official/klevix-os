// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// One setting: icon, title and description on the left, the control (the
// children) on the right. With `clickable` the whole row opens something
// and shows a chevron.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Rectangle {
    id: row

    property string title: ""
    property string description: ""
    property string iconName: ""
    property bool clickable: false
    property bool last: false
    default property alias control: trailing.data
    signal clicked()

    implicitHeight: Math.max(64, layout.implicitHeight + 24)
    Layout.fillWidth: true
    color: clickable && mouse.containsMouse ? Theme.surfaceHover : "transparent"
    radius: Theme.radiusSmall
    activeFocusOnTab: clickable
    Accessible.role: clickable ? Accessible.Button : Accessible.Grouping
    Accessible.name: title
    Accessible.description: description
    Keys.onReturnPressed: if (clickable) row.clicked()
    Keys.onSpacePressed: if (clickable) row.clicked()
    border.width: activeFocus ? 2 : 0
    border.color: Theme.accent

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: row.clickable
        hoverEnabled: row.clickable
        cursorShape: row.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: row.clicked()
    }

    RowLayout {
        id: layout
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 14

        KIcon {
            visible: row.iconName.length > 0
            name: row.iconName
            size: 20
            color: Theme.textMuted
        }
        ColumnLayout {
            spacing: 2
            Layout.fillWidth: true
            Text {
                text: row.title
                color: Theme.text
                font.pixelSize: Theme.textBody + 1
                font.weight: Font.Medium
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Text {
                visible: row.description.length > 0
                text: row.description
                color: Theme.textMuted
                font.pixelSize: Theme.textBody - 1
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
        RowLayout {
            id: trailing
            spacing: 8
        }
        KIcon {
            visible: row.clickable
            name: "go-next-symbolic"
            size: 16
            color: Theme.textFaint
        }
    }

    Rectangle {
        visible: !row.last
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: 1
        color: Theme.line
    }
}
