// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// One line of a specification list: a label and a selectable value.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Item {
    id: spec

    property string label: ""
    property string value: ""
    property bool last: false
    property bool placeholder: false

    implicitHeight: Math.max(46, valueText.implicitHeight + 26)
    Layout.fillWidth: true
    Accessible.role: Accessible.StaticText
    Accessible.name: label + ": " + value

    Text {
        id: labelText
        x: 16
        y: 13
        width: 150
        text: spec.label
        color: Theme.textMuted
        font.pixelSize: Theme.textBody
        elide: Text.ElideRight
    }

    TextEdit {
        id: valueText
        x: labelText.x + labelText.width + 16
        y: 13
        width: spec.width - x - 16
        text: spec.value
        readOnly: true
        selectByMouse: true
        color: spec.placeholder ? Theme.textFaint : Theme.text
        selectionColor: Theme.accent
        selectedTextColor: Theme.onAccent
        font.family: Theme.font
        font.pixelSize: Theme.textBody
        font.weight: spec.placeholder ? Font.Normal : Font.Medium
        wrapMode: TextEdit.Wrap
        activeFocusOnTab: false
    }

    Rectangle {
        visible: !spec.last
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: 1
        color: Theme.line
    }
}
