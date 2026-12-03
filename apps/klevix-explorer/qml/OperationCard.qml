// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The running copy, move or delete: what, how far, and Cancel.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Card {
    id: card

    width: 380
    padding: 16
    implicitHeight: column.implicitHeight + 32
    visible: opacity > 0
    opacity: FileOperations.busy ? 1 : 0
    color: Theme.dark ? "#1B2234" : "#FFFFFF"
    border.color: Theme.lineStrong
    Behavior on opacity { NumberAnimation { duration: Theme.normal } }

    ColumnLayout {
        id: column
        width: parent.width
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Spinner {
                size: 16
            }
            Text {
                Layout.fillWidth: true
                text: FileOperations.title
                color: Theme.text
                font.pixelSize: Theme.textBody
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                visible: FileOperations.progress >= 0
                text: Math.round(FileOperations.progress * 100) + "%"
                color: Theme.textMuted
                font.pixelSize: Theme.textSmall + 1
            }
        }
        Bar {
            Layout.fillWidth: true
            value: Math.max(0, FileOperations.progress)
            indeterminate: FileOperations.progress < 0
            tone: Theme.accent
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.fillWidth: true
                text: FileOperations.progress < 0 ? "Counting…"
                    : FileOperations.detail + (FileOperations.queued > 0 ? "   ·   " + FileOperations.queued + " more waiting" : "")
                color: Theme.textMuted
                font.pixelSize: Theme.textSmall + 1
                elide: Text.ElideMiddle
            }
            KButton {
                text: "Cancel"
                kind: "ghost"
                implicitHeight: 28
                onClicked: FileOperations.cancel()
            }
        }
    }
}
