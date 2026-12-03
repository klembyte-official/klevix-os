// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A themed icon by name (from the Klevix icon theme), tinted for monochrome
// symbolic icons. Set color to "transparent" for full-colour icons.

import QtQuick
import QtQuick.Controls.impl as Impl
import org.klevix.ui

Impl.IconImage {
    property int size: 18
    width: size
    height: size
    sourceSize: Qt.size(size, size)
    color: Theme.text
    fillMode: Image.PreserveAspectFit
}
