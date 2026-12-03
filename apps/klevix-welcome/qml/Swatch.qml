// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A round accent colour choice with a ring when selected.

import QtQuick
import org.klevix.ui

Item {
    id: swatch

    property color tint: "#FF7A2F"
    property string name: ""
    property bool selected: false
    signal picked()

    implicitWidth: 40
    implicitHeight: 40
    activeFocusOnTab: true
    Accessible.role: Accessible.RadioButton
    Accessible.name: name
    Accessible.checkable: true
    Accessible.checked: selected
    Keys.onSpacePressed: picked()
    Keys.onReturnPressed: picked()

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: "transparent"
        border.width: 2
        border.color: swatch.activeFocus ? Theme.text : swatch.tint
        opacity: swatch.selected || swatch.activeFocus ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    }

    Rectangle {
        anchors.centerIn: parent
        width: swatch.selected ? 28 : (mouse.containsMouse ? 32 : 30)
        height: width
        radius: width / 2
        color: swatch.tint
        Behavior on width { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }

        KIcon {
            anchors.centerIn: parent
            visible: swatch.selected
            name: "object-select-symbolic"
            size: 14
            color: (0.299 * swatch.tint.r + 0.587 * swatch.tint.g + 0.114 * swatch.tint.b) > 0.6 ? "#0B0F1A" : "#FFFFFF"
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: swatch.picked()
    }
}
