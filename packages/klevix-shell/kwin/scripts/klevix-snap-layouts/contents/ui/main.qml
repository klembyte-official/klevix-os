// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
// Snap layouts: Meta+Z shows a small picker of window layouts over the active
// window's screen; choosing a zone moves and resizes the window into it.
//
// Only the shortcut lives here. The picker is created when it is opened and
// destroyed when it closes, so the script costs nothing until it is used.

import QtQuick
import org.kde.kwin

Item {
    id: root

    function toggle() {
        if (picker.item) {
            picker.item.close();
            return;
        }
        const window = Workspace.activeWindow;
        if (!window || !window.normalWindow || window.specialWindow || !window.moveable || !window.resizeable) {
            return;
        }
        picker.targetWindow = window;
        picker.active = true;
    }

    ShortcutHandler {
        name: "Klevix Snap Layouts"
        text: "Show snap layouts for the active window"
        sequence: "Meta+Z"
        onActivated: root.toggle()
    }

    Loader {
        id: picker

        property var targetWindow: null

        active: false
        source: "SnapPicker.qml"
        onLoaded: item.openFor(targetWindow)

        Connections {
            target: picker.item
            function onFinished() {
                // Unload after the closing event has been handled.
                Qt.callLater(() => {
                    picker.active = false;
                    picker.targetWindow = null;
                });
            }
        }
    }
}
