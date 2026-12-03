// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Text {
    color: Theme.textMuted
    font.pixelSize: Theme.textBody
    font.weight: Font.DemiBold
    Layout.topMargin: 10
    Layout.fillWidth: true
    elide: Text.ElideRight
    Accessible.role: Accessible.Heading
}
