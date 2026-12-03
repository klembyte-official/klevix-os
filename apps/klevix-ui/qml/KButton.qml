// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Klevix button. kind: "primary" (accent), "secondary", "ghost" or "danger".

import QtQuick
import QtQuick.Templates as T
import org.klevix.ui

T.Button {
    id: control

    property string kind: "secondary"
    property string iconName: ""
    property bool busy: false

    implicitWidth: Math.max(implicitBackgroundWidth, implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: 36
    leftPadding: text.length ? 16 : 9
    rightPadding: text.length ? 16 : 9
    font.family: Theme.font
    font.pixelSize: Theme.textBody
    font.weight: Font.DemiBold
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: text

    readonly property color fill: {
        if (kind === "primary") return Theme.accent
        if (kind === "danger") return Theme.wash(Theme.bad, 0.16)
        if (kind === "ghost") return "transparent"
        return Theme.surfaceRaised
    }
    readonly property color ink: kind === "primary" ? Theme.onAccent : kind === "danger" ? Theme.bad : Theme.text

    contentItem: Item {
        implicitWidth: row.implicitWidth
        implicitHeight: row.implicitHeight
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 8
            Spinner {
                visible: control.busy
                size: 14
                color: control.ink
                anchors.verticalCenter: parent.verticalCenter
            }
            KIcon {
                visible: control.iconName.length > 0 && !control.busy
                name: control.iconName
                size: 16
                color: control.ink
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                visible: control.text.length > 0
                text: control.text
                font: control.font
                color: control.ink
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    background: Rectangle {
        implicitWidth: 36
        implicitHeight: 36
        radius: Theme.radiusSmall
        color: {
            if (control.down) return control.kind === "primary" ? Qt.darker(control.fill, 1.15) : Theme.surfaceRaised
            if (control.hovered && control.enabled)
                return control.kind === "primary" ? Qt.lighter(control.fill, 1.08)
                     : control.kind === "danger" ? Theme.wash(Theme.bad, 0.24) : Theme.surfaceHover
            return control.fill
        }
        border.width: control.visualFocus ? 2 : (control.kind === "secondary" ? 1 : 0)
        border.color: control.visualFocus ? Theme.accent : Theme.line
        Behavior on color { ColorAnimation { duration: Theme.fast } }
    }
    opacity: enabled ? 1 : 0.5
}
