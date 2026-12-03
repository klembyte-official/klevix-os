// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
// Snap layouts: Meta+Z, or resting the pointer on a window's maximise button,
// shows a small picker of window layouts; choosing a zone moves and resizes
// the window into it.
//
// The picker is created when it is opened and destroyed when it closes. The
// hover check only compares a few numbers per pointer move, and only for the
// active window.

import QtQuick
import org.kde.kwin

Item {
    id: root

    // Rest the pointer this long on the maximise button to open the picker.
    readonly property int hoverDelay: 550

    function canSnap(window) {
        return window && window.normalWindow && !window.specialWindow && window.moveable && window.resizeable;
    }

    function toggle() {
        if (picker.item) {
            picker.item.close();
            return;
        }
        const window = Workspace.activeWindow;
        if (!canSnap(window)) {
            return;
        }
        picker.targetWindow = window;
        picker.anchorRect = null;
        picker.active = true;
    }

    // Where the maximise button of a window is, in screen coordinates. The
    // Klevix title bar (Breeze, ButtonsOnRight=IAX: minimise, maximise,
    // close) has square buttons about as wide as the bar is high minus its
    // margins; the second slot from the right is the maximise button.
    function maximiseButton(window) {
        if (!window || window.noBorder || window.fullScreen || !window.maximizable) {
            return null;
        }
        const frame = window.frameGeometry;
        const client = window.clientGeometry;
        const bar = client.y - frame.y;
        if (bar < 16 || bar > 80) {
            return null;
        }
        const right = frame.x + frame.width;
        return Qt.rect(right - 1.9 * bar, frame.y, 0.9 * bar, bar);
    }

    function inside(point, rect) {
        return rect && point.x >= rect.x && point.x < rect.x + rect.width && point.y >= rect.y && point.y < rect.y + rect.height;
    }

    ShortcutHandler {
        name: "Klevix Snap Layouts"
        text: "Show snap layouts for the active window"
        sequence: "Meta+Z"
        onActivated: root.toggle()
    }

    // Hovering the maximise button of the active window.
    property var hoverWindow: null
    property var hoverRect: null

    Connections {
        target: Workspace
        function onCursorPosChanged() {
            if (picker.active) {
                return;
            }
            const window = Workspace.activeWindow;
            const pos = Workspace.cursorPos;
            // Cheap rejections first: most pointer moves are nowhere near a title bar.
            if (!window || window.move || window.resize || pos.y < window.frameGeometry.y
                    || pos.y > window.frameGeometry.y + 80) {
                hoverTimer.stop();
                return;
            }
            const rect = root.maximiseButton(window);
            if (rect && root.inside(pos, rect) && root.canSnap(window)) {
                if (root.hoverWindow !== window || !hoverTimer.running) {
                    root.hoverWindow = window;
                    root.hoverRect = rect;
                    hoverTimer.restart();
                }
            } else {
                hoverTimer.stop();
            }
        }
        function onWindowActivated() {
            hoverTimer.stop();
        }
    }

    Timer {
        id: hoverTimer
        interval: root.hoverDelay
        onTriggered: {
            const window = root.hoverWindow;
            // Still there, and not clicked (a click maximises or starts a move).
            if (!window || window !== Workspace.activeWindow || window.move
                    || !root.inside(Workspace.cursorPos, root.maximiseButton(window))) {
                return;
            }
            picker.targetWindow = window;
            picker.anchorRect = root.maximiseButton(window);
            picker.active = true;
        }
    }

    Loader {
        id: picker

        property var targetWindow: null
        // Set when opened from the maximise button: the picker opens below
        // it and closes again once the pointer leaves both.
        property var anchorRect: null

        active: false
        source: "SnapPicker.qml"
        onLoaded: item.openFor(targetWindow, anchorRect)

        Connections {
            target: picker.item
            function onFinished() {
                // Unload after the closing event has been handled.
                Qt.callLater(() => {
                    picker.active = false;
                    picker.targetWindow = null;
                    picker.anchorRect = null;
                });
            }
        }
    }
}
