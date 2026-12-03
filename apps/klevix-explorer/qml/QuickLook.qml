// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Quick Look: Space on a picture or a text file shows it over the window.
// Left and right step through the folder, Space or Escape closes, Enter opens.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import org.klevix.ui

Popup {
    id: look

    property Item tab
    property string path: ""
    property string kind: ""
    property string text: ""

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: parent ? Math.min(parent.width - 80, 1100) : 800
    height: parent ? Math.min(parent.height - 80, 820) : 600
    padding: 0
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.6) }
    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.normal }
            NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: Theme.normal; easing.type: Easing.OutCubic }
        }
    }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Theme.fast } }

    property size natural: Qt.size(0, 0)

    function showPath(p) {
        path = p
        kind = Explorer.previewKind(p)
        natural = kind === "image" ? Explorer.imageSize(p) : Qt.size(0, 0)
        text = kind === "text" ? Explorer.readText(p) : ""
    }
    // Preview the selected item of a tab; false when there is nothing to show.
    function showFor(t) {
        tab = t
        const paths = t.model.selectedPaths()
        if (!paths.length) return false
        showPath(paths[0])
        open()
        return true
    }
    function step(delta) {
        if (!tab) return
        const n = tab.model.count
        let i = tab.model.indexOfPath(path)
        for (let k = 0; k < n; k++) {
            i = (i + delta + n) % n
            if (!tab.model.isDirAt(i)) break
        }
        if (i < 0 || tab.model.isDirAt(i)) return
        tab.currentIndex = i
        tab.model.select(i, 0)
        tab.view.positionViewAtIndex(i, GridView.Contain)
        showPath(tab.model.pathAt(i))
    }

    background: Rectangle {
        radius: Theme.radius + 2
        color: Theme.dark ? "#121827" : "#FFFFFF"
        border.width: 1
        border.color: Theme.lineStrong
    }

    contentItem: FocusScope {
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Escape) look.close()
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) look.step(-1)
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) look.step(1)
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { Explorer.open(look.path); look.close() }
            else return
            event.accepted = true
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 14
                Layout.leftMargin: 20
                spacing: 12
                Text {
                    Layout.fillWidth: true
                    text: Explorer.fileName(look.path)
                    color: Theme.text
                    font.pixelSize: Theme.textLarge
                    font.weight: Font.DemiBold
                    elide: Text.ElideMiddle
                }
                Text {
                    text: look.kind === "image" && look.natural.width > 0
                          ? look.natural.width + " × " + look.natural.height : ""
                    color: Theme.textMuted
                    font.pixelSize: Theme.textSmall + 1
                }
                KButton {
                    text: "Open"
                    kind: "primary"
                    implicitHeight: 32
                    onClicked: { Explorer.open(look.path); look.close() }
                }
                ToolIcon {
                    iconName: "window-close-symbolic"
                    tip: "Close (Space)"
                    onClicked: look.close()
                }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.line
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Image {
                    id: image
                    // Never larger than the picture itself (small images stay sharp).
                    readonly property real fit: look.natural.width > 0
                        ? Math.min(1, (parent.width - 32) / look.natural.width, (parent.height - 32) / look.natural.height) : 1
                    anchors.centerIn: parent
                    width: look.natural.width > 0 ? Math.round(look.natural.width * fit) : parent.width - 32
                    height: look.natural.height > 0 ? Math.round(look.natural.height * fit) : parent.height - 32
                    visible: look.kind === "image"
                    source: look.kind === "image" && look.visible ? Explorer.fileUrl(look.path) : ""
                    sourceSize: Qt.size(Math.min(2560, Math.max(1, width * 2)), Math.min(2560, Math.max(1, height * 2)))
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                    smooth: true
                }
                Spinner {
                    anchors.centerIn: parent
                    visible: look.kind === "image" && image.status === Image.Loading
                }

                ScrollView {
                    anchors.fill: parent
                    anchors.margins: 4
                    visible: look.kind === "text"
                    clip: true
                    TextArea {
                        text: look.text
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        color: Theme.text
                        font.family: "monospace"
                        font.pixelSize: Theme.textBody
                        padding: 16
                        background: null
                        textFormat: TextEdit.PlainText
                    }
                }

                EmptyState {
                    anchors.centerIn: parent
                    visible: look.kind === ""
                    iconName: "document-preview-symbolic"
                    title: "No preview"
                    text: "Press Enter to open it with its app."
                }
            }
        }
    }
}
