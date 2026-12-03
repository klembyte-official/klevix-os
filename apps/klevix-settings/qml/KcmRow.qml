// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A setting row that opens a page of KDE System Settings for the details.

import QtQuick
import org.klevix.ui

SettingRow {
    id: row

    property string module: ""

    clickable: true
    Accessible.description: description + (description.length ? " " : "") + "Opens in System Settings."
    onClicked: {
        if (!Desktop.openSettings(module))
            Notifier.show("Could not open " + title + ".", "bad")
    }
}
