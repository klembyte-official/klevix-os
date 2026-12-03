// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// In-place rename (F2): the name without its extension is selected, Enter
// renames, Escape or clicking elsewhere keeps the old name.

import QtQuick
import QtQuick.Templates as T
import org.klevix.ui

T.TextField {
    id: field

    property string originalName: ""
    property bool isDir: false
    signal commit(string name)
    signal cancelled()

    property bool done: false

    font.family: Theme.font
    font.pixelSize: Theme.textBody
    color: Theme.text
    selectionColor: Theme.accent
    selectedTextColor: Theme.onAccent
    leftPadding: 6
    rightPadding: 6
    topPadding: 4
    bottomPadding: 4
    selectByMouse: true
    background: Rectangle {
        radius: Theme.radiusTiny
        color: Theme.surfaceRaised
        border.width: 2
        border.color: Theme.accent
    }

    Component.onCompleted: {
        text = originalName
        forceActiveFocus()
        const dot = isDir ? -1 : originalName.lastIndexOf(".")
        select(0, dot > 0 ? dot : originalName.length)
    }

    function finish(save) {
        if (done) return
        done = true
        if (save && text.trim().length && text !== originalName) field.commit(text.trim())
        else field.cancelled()
    }

    Keys.onReturnPressed: finish(true)
    Keys.onEnterPressed: finish(true)
    Keys.onEscapePressed: finish(false)
    onActiveFocusChanged: if (!activeFocus) finish(true)
}
