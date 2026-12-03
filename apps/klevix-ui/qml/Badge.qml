// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A small label. tone: "accent", "good", "warning", "bad", "info", "neutral".

import QtQuick
import org.klevix.ui

Rectangle {
    id: badge

    property string text: ""
    property string tone: "neutral"
    readonly property color ink: tone === "accent" ? Theme.accent
                               : tone === "good" ? Theme.good
                               : tone === "warning" ? Theme.warning
                               : tone === "bad" ? Theme.bad
                               : tone === "info" ? Theme.info : Theme.textMuted

    implicitWidth: label.implicitWidth + 16
    implicitHeight: 22
    radius: 11
    color: Theme.wash(ink, tone === "neutral" ? 0.12 : 0.16)

    Text {
        id: label
        anchors.centerIn: parent
        text: badge.text
        color: badge.ink
        font.pixelSize: Theme.textSmall
        font.weight: Font.DemiBold
    }
}
