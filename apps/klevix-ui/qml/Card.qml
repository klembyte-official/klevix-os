// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A rounded surface. Set `clickable` for a card that reacts to the pointer
// and the keyboard. Children are laid out inside the padding.

import QtQuick
import org.klevix.ui

Rectangle {
    id: card

    property bool clickable: false
    property bool highlighted: false
    property int padding: Theme.pad
    readonly property bool hovered: mouse.containsMouse
    default property alias content: inner.data
    signal clicked()

    radius: Theme.radius
    color: clickable && mouse.containsMouse ? Theme.surfaceHover : Theme.surface
    border.width: 1
    border.color: highlighted ? Theme.accentLine : Theme.line
    implicitWidth: 240
    implicitHeight: inner.childrenRect.height + padding * 2
    Behavior on color { ColorAnimation { duration: Theme.fast } }

    Accessible.role: clickable ? Accessible.Button : Accessible.Grouping
    activeFocusOnTab: clickable
    Keys.onReturnPressed: if (clickable) card.clicked()
    Keys.onSpacePressed: if (clickable) card.clicked()

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: card.clickable
        hoverEnabled: card.clickable
        cursorShape: card.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: card.clicked()
    }

    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: card.padding
    }

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: "transparent"
        border.width: 2
        border.color: Theme.accent
        visible: card.activeFocus
    }
}
