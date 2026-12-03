// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A centred modal card with a title, a message, optional content and buttons
// (KButton children of `buttons`, right-aligned).

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import org.klevix.ui

Popup {
    id: dialog

    property string title: ""
    property string message: ""
    property string iconName: ""
    property color iconTone: Theme.accent
    default property alias content: body.data
    property alias buttons: buttonRow.data

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(460, parent ? parent.width - 48 : 460)
    padding: 24
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, Theme.dark ? 0.5 : 0.25) }

    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.normal }
            NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: Theme.normal; easing.type: Easing.OutCubic }
        }
    }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Theme.fast } }

    background: Rectangle {
        radius: Theme.radius + 2
        color: Theme.dark ? "#1B2234" : "#FFFFFF"
        border.width: 1
        border.color: Theme.lineStrong
    }

    contentItem: ColumnLayout {
        spacing: 16

        RowLayout {
            spacing: 14
            Layout.fillWidth: true
            Rectangle {
                visible: dialog.iconName.length > 0
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                Layout.alignment: Qt.AlignTop
                radius: 12
                color: Theme.wash(dialog.iconTone, 0.16)
                KIcon {
                    anchors.centerIn: parent
                    name: dialog.iconName
                    size: 20
                    color: dialog.iconTone
                }
            }
            ColumnLayout {
                spacing: 6
                Layout.fillWidth: true
                Text {
                    text: dialog.title
                    color: Theme.text
                    font.family: Theme.display
                    font.pixelSize: Theme.titleSmall + 1
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
                Text {
                    visible: dialog.message.length > 0
                    text: dialog.message
                    color: Theme.textMuted
                    font.pixelSize: Theme.textBody
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
        }

        ColumnLayout {
            id: body
            spacing: 8
            Layout.fillWidth: true
            visible: children.length > 0
        }

        RowLayout {
            id: buttonRow
            spacing: 8
            Layout.alignment: Qt.AlignRight
            Layout.topMargin: 4
        }
    }
}
