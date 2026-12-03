// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A context or drop-down menu in the Klevix look. Fill it with KMenuItem,
// MenuSeparator and nested KMenu.

import QtQuick
import QtQuick.Controls.Basic
import org.klevix.ui

Menu {
    id: menu

    padding: 6
    implicitWidth: 284
    font.family: Theme.font
    font.pixelSize: Theme.textBody
    overlap: 4

    delegate: KMenuItem {}

    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.fast } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Theme.fast } }

    background: Rectangle {
        implicitWidth: 284
        radius: Theme.radiusSmall + 2
        color: Theme.dark ? "#1B2234" : "#FFFFFF"
        border.width: 1
        border.color: Theme.lineStrong
    }
}
