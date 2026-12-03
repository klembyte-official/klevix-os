// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

ColumnLayout {
    id: root

    property string iconName: "folder-symbolic"
    property string title: ""
    property string text: ""
    property color tone: Theme.textMuted

    spacing: 10

    Rectangle {
        Layout.alignment: Qt.AlignHCenter
        Layout.bottomMargin: 6
        width: 72
        height: 72
        radius: 22
        color: Theme.wash(root.tone, 0.10)
        KIcon {
            anchors.centerIn: parent
            name: root.iconName
            size: 32
            color: root.tone
        }
    }
    Text {
        Layout.alignment: Qt.AlignHCenter
        text: root.title
        color: Theme.text
        font.family: Theme.display
        font.pixelSize: Theme.titleSmall
        font.weight: Font.DemiBold
    }
    Text {
        Layout.alignment: Qt.AlignHCenter
        Layout.maximumWidth: 380
        visible: root.text.length > 0
        text: root.text
        color: Theme.textMuted
        font.pixelSize: Theme.textBody
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }
}
