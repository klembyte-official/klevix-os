// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Properties of one or more items: type, where it is, size (folders are
// counted in the background), dates, owner and who may read or change it.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import org.klevix.ui

KDialog {
    id: dialog

    property var paths: []
    property var info: ({})
    property int token: -1
    property real bytes: 0
    property real files: 0
    property real folders: 0
    property bool counting: false
    readonly property bool multiple: paths.length > 1
    readonly property bool needsCount: multiple || !!info.isDir

    width: Math.min(500, parent ? parent.width - 48 : 500)
    title: multiple ? paths.length + " items" : (info.name || Places.displayName(info.path || ""))
    message: multiple ? "In " + Places.displayName(Explorer.parentPath(paths[0])) : (info.type || "")

    function show(list) {
        paths = list
        info = Explorer.properties(list[0])
        bytes = multiple ? 0 : (info.size || 0)
        files = 0
        folders = 0
        counting = needsCount
        token = needsCount ? Explorer.computeSize(list) : -1
        open()
    }
    onClosed: if (counting) Explorer.cancelSize()

    Connections {
        target: Explorer
        function onSizeReady(token, bytes, files, folders, done) {
            if (token !== dialog.token) return
            dialog.bytes = bytes
            dialog.files = files
            dialog.folders = folders
            if (done) dialog.counting = false
        }
    }

    component InfoRow: RowLayout {
        property string label
        property string value
        visible: value.length > 0
        spacing: 16
        Layout.fillWidth: true
        Text {
            text: parent.label
            color: Theme.textMuted
            font.pixelSize: Theme.textBody
            Layout.preferredWidth: 110
            Layout.alignment: Qt.AlignTop
        }
        Text {
            text: parent.value
            color: Theme.text
            font.pixelSize: Theme.textBody
            wrapMode: Text.WrapAnywhere
            Layout.fillWidth: true
            textFormat: Text.PlainText
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: Theme.line
    }
    InfoRow { label: "Location"; value: dialog.multiple ? Explorer.parentPath(dialog.paths[0]) : (dialog.info.location || "") }
    InfoRow { label: "Link to"; value: dialog.multiple ? "" : (dialog.info.target || "") }
    InfoRow {
        label: "Size"
        value: Explorer.formatBytes(dialog.bytes) + (dialog.counting ? "  (counting…)" : "")
    }
    InfoRow {
        label: "Contains"
        value: dialog.needsCount ? (dialog.files + (dialog.files === 1 ? " file, " : " files, ")
                                    + Math.max(0, dialog.folders - (dialog.multiple ? 0 : 1)) + " folders") : ""
    }
    InfoRow { label: "Type"; value: dialog.multiple ? "" : (dialog.info.mimeType || "") }
    InfoRow { label: "Modified"; value: dialog.multiple ? "" : (dialog.info.modified || "") }
    InfoRow { label: "Created"; value: dialog.multiple ? "" : (dialog.info.created || "") }
    InfoRow { label: "Opened"; value: dialog.multiple ? "" : (dialog.info.accessed || "") }
    Rectangle {
        visible: !dialog.multiple
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: Theme.line
    }
    InfoRow { label: "Owner"; value: dialog.multiple ? "" : (dialog.info.owner || "") + " (" + (dialog.info.ownerAccess || "") + ")" }
    InfoRow { label: "Group"; value: dialog.multiple ? "" : (dialog.info.group || "") + " (" + (dialog.info.groupAccess || "") + ")" }
    InfoRow { label: "Everyone else"; value: dialog.multiple ? "" : (dialog.info.otherAccess || "") }

    buttons: [
        KButton { text: "Close"; kind: "primary"; onClicked: dialog.close() }
    ]
}
