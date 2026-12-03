// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

import QtQuick
import QtQuick.Templates as T
import org.klevix.ui

T.TextField {
    id: control

    property string iconName: ""

    implicitWidth: 260
    implicitHeight: 38
    leftPadding: iconName.length ? 38 : 14
    rightPadding: 14
    font.family: Theme.font
    font.pixelSize: Theme.textBody
    color: Theme.text
    placeholderTextColor: Theme.textFaint
    selectionColor: Theme.accent
    selectedTextColor: Theme.onAccent
    verticalAlignment: TextInput.AlignVCenter
    Accessible.name: placeholderText

    background: Rectangle {
        radius: Theme.radiusSmall
        color: Theme.surfaceRaised
        border.width: control.activeFocus ? 2 : 1
        border.color: control.activeFocus ? Theme.accent : Theme.line
        KIcon {
            visible: control.iconName.length > 0
            name: control.iconName
            size: 16
            color: Theme.textMuted
            anchors.left: parent.left
            anchors.leftMargin: 13
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    Text {
        x: control.leftPadding
        anchors.verticalCenter: parent.verticalCenter
        text: control.placeholderText
        color: control.placeholderTextColor
        font: control.font
        visible: !control.length && !control.preeditText
    }
}
