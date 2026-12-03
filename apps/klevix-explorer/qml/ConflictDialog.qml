// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A name is taken where files are copied or moved: keep both, replace, or
// skip (optionally for every conflict of this job).

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import org.klevix.ui

KDialog {
    id: dialog

    iconName: "messagebox_warning-symbolic"
    iconTone: Theme.warning
    title: "“" + FileOperations.conflictName + "” is already there"
    message: (FileOperations.conflictIsDir ? "A folder with this name is already in "
                                           : "A file with this name is already in ")
             + Places.displayName(FileOperations.conflictFolder) + "."
             + (FileOperations.conflictIsDir ? " Replacing merges the two folders." : "")
    closePolicy: Popup.NoAutoClose
    visible: FileOperations.conflictPending

    function answer(a) {
        FileOperations.answerConflict(a, all.checked)
        all.checked = false
    }

    RowLayout {
        spacing: 12
        Layout.fillWidth: true
        KSwitch { id: all }
        Text {
            text: "Do this for every conflict"
            color: Theme.text
            font.pixelSize: Theme.textBody
            Layout.fillWidth: true
            MouseArea {
                anchors.fill: parent
                onClicked: all.toggle()
            }
        }
    }

    buttons: [
        KButton { text: "Stop"; kind: "ghost"; onClicked: dialog.answer(FileOperations.CancelAll) },
        KButton { text: "Skip"; onClicked: dialog.answer(FileOperations.Skip) },
        KButton { text: "Replace"; onClicked: dialog.answer(FileOperations.Replace) },
        KButton { text: "Keep both"; kind: "primary"; onClicked: dialog.answer(FileOperations.KeepBoth) }
    ]
}
