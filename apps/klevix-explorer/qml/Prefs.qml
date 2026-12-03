// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// What the explorer remembers per user (~/.config/klevix/org.klevix.explorer.conf),
// shared by all its windows.

pragma Singleton

import QtQuick
import QtCore

Settings {
    category: "View"

    property string viewMode: "grid"   // "grid" or "list"
    property string sortKey: "name"    // "name", "modified", "type", "size"
    property bool sortDescending: false
    property bool showHidden: false
    property int sidebarWidth: 240
    property int nameColumn: 340
}
