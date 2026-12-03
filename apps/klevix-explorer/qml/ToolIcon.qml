// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A square toolbar button with an icon (and an optional label) and a tooltip.

import QtQuick
import QtQuick.Templates as T
import QtQuick.Controls.Basic
import org.klevix.ui

T.Button {
    id: control

    property string iconName: ""
    property string tip: ""
    property bool active: false

    implicitWidth: text.length ? row.implicitWidth + 20 : 34
    implicitHeight: 34
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    font.family: Theme.font
    font.pixelSize: Theme.textBody
    font.weight: Font.Medium
    Accessible.name: tip || text

    ToolTip.visible: hovered && tip.length > 0
    ToolTip.delay: 600
    ToolTip.text: tip

    contentItem: Item {
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 7
            KIcon {
                name: control.iconName
                size: 17
                color: control.active ? Theme.accent : Theme.text
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                visible: control.text.length > 0
                text: control.text
                font: control.font
                color: Theme.text
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    background: Rectangle {
        radius: Theme.radiusTiny + 2
        color: control.down ? Theme.wash(Theme.text, 0.10)
             : control.active ? Theme.accentSoft
             : control.hovered && control.enabled ? Theme.wash(Theme.text, Theme.dark ? 0.06 : 0.05) : "transparent"
        border.width: control.visualFocus ? 2 : 0
        border.color: Theme.accent
        Behavior on color { ColorAnimation { duration: Theme.fast } }
    }
    opacity: enabled ? 1 : 0.35
}
