// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A card holding a stack of SettingRows (mark the final one `last`).

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Card {
    id: group

    default property alias rows: column.data

    padding: 4
    implicitWidth: 320
    implicitHeight: column.implicitHeight + padding * 2
    Layout.fillWidth: true

    ColumnLayout {
        id: column
        width: parent.width
        spacing: 0
    }
}
