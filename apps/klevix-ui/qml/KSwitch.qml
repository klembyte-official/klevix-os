// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

import QtQuick
import QtQuick.Templates as T
import org.klevix.ui

T.Switch {
    id: control
    implicitWidth: 44
    implicitHeight: 24
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: text

    indicator: Rectangle {
        width: 44
        height: 24
        radius: 12
        color: control.checked ? Theme.accent : (control.hovered ? Theme.surfaceHover : Theme.surfaceRaised)
        border.width: control.visualFocus ? 2 : 1
        border.color: control.visualFocus ? Theme.text : (control.checked ? Theme.accent : Theme.lineStrong)
        opacity: control.enabled ? 1 : 0.5
        Behavior on color { ColorAnimation { duration: Theme.fast } }

        Rectangle {
            width: 16
            height: 16
            radius: 8
            y: 4
            x: control.checked ? parent.width - width - 4 : 4
            color: control.checked ? Theme.onAccent : Theme.textMuted
            Behavior on x { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
        }
    }
    contentItem: Item {}
}
