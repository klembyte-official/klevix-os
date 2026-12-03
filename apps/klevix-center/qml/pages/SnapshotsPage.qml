// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Snapshots: the system as it was before each update. Going back keeps your
// files in Home and keeps the current system, so it can be undone.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    id: page

    property Item shell
    property var snapshots: []
    property bool loaded: false
    property bool available: true
    property int confirm: -1
    readonly property string doneText: CenterState.rollbackDone

    title: "Snapshots"
    subtitle: "Go back to how your system was before an update. Your files in Home are never touched."

    function load() {
        lister.found = []
        lister.start("klevix", ["--json", "rollback"])
    }
    Component.onCompleted: load()

    function when(date) {
        const d = new Date(String(date).replace(" ", "T"))
        return isNaN(d.getTime()) ? String(date) : d.toLocaleString(Qt.locale(), "d MMMM yyyy, HH:mm")
    }
    function label(s) {
        if (s.description === "klevix update") return s.type === "post" ? "After an update" : "Before an update"
        if (s.description.indexOf("klevix install") === 0) return "Before installing " + s.description.substring(15)
        if (s.description.indexOf("installer") >= 0 || s.number === 1) return "Fresh install"
        return s.description || "Snapshot"
    }

    Process {
        id: lister
        property var found: []
        onJsonEvent: data => {
            if (data.event === "snapshot") {
                const f = lister.found.slice()
                f.push(data)
                lister.found = f
            } else if (data.event === "error") {
                page.available = false
            }
        }
        onFinished: code => {
            page.snapshots = lister.found.slice().reverse()
            page.loaded = true
            if (code !== 0 && lister.found.length === 0) page.available = false
        }
    }

    Connections {
        target: CenterState
        function onRollbackFinished() { page.load() }
    }

    Banner {
        Layout.fillWidth: true
        visible: page.doneText.length > 0
        tone: "good"
        title: "Restart to finish"
        text: page.doneText
        actionText: "Restart…"
        onAction: Desktop.startDetached("dbus-send", ["--session", "--type=method_call", "--dest=org.kde.LogoutPrompt",
                                                      "/LogoutPrompt", "org.kde.LogoutPrompt.promptReboot"])
    }

    Card {
        Layout.fillWidth: true
        visible: page.loaded && (!page.available || page.snapshots.length === 0)
        implicitHeight: 210
        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(parent.width, 460)
            spacing: 10
            KIcon { Layout.alignment: Qt.AlignHCenter; name: "document-revert-symbolic"; size: 40; color: Theme.textFaint }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: page.available ? "No snapshots yet" : "Snapshots are not set up"
                color: Theme.text
                font.pixelSize: Theme.textLarge
                font.weight: Font.DemiBold
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: page.available ? "Klevix takes one automatically before every update."
                                     : "This system was installed without Btrfs snapshots."
                color: Theme.textMuted
            }
        }
    }

    Spinner { Layout.alignment: Qt.AlignHCenter; visible: !page.loaded; size: 28 }

    Card {
        Layout.fillWidth: true
        visible: page.snapshots.length > 0
        padding: 6
        implicitHeight: snapCol.implicitHeight + 12
        ColumnLayout {
            id: snapCol
            width: parent.width
            spacing: 0
            Repeater {
                model: page.snapshots
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    implicitHeight: 64
                    radius: Theme.radiusSmall
                    color: rowMouse.containsMouse ? Theme.surfaceHover : "transparent"
                    MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 14
                        Rectangle {
                            width: 36
                            height: 36
                            radius: 11
                            color: Theme.wash(row.modelData.type === "post" ? Theme.good : Theme.accent, 0.14)
                            Text {
                                anchors.centerIn: parent
                                text: row.modelData.number
                                color: row.modelData.type === "post" ? Theme.good : Theme.accent
                                font.weight: Font.DemiBold
                                font.pixelSize: Theme.textBody - 1
                            }
                        }
                        ColumnLayout {
                            spacing: 2
                            Layout.fillWidth: true
                            Text {
                                text: page.label(row.modelData)
                                color: Theme.text
                                font.pixelSize: Theme.textBody + 1
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: page.when(row.modelData.date)
                                color: Theme.textFaint
                                font.pixelSize: Theme.textSmall + 1
                            }
                        }
                        KButton {
                            // Always there for the keyboard and screen readers; quiet until hovered.
                            visible: !CenterState.rollbackRunning
                            opacity: rowMouse.containsMouse || hovered || activeFocus || page.confirm === row.modelData.number ? 1 : 0.35
                            text: page.confirm === row.modelData.number ? "Go back to this?" : "Go back"
                            kind: page.confirm === row.modelData.number ? "primary" : "secondary"
                            onClicked: {
                                if (page.confirm !== row.modelData.number) {
                                    page.confirm = row.modelData.number
                                    return
                                }
                                page.confirm = -1
                                CenterState.startRollback(row.modelData.number)
                            }
                        }
                        Spinner { visible: CenterState.rollbackRunning && page.confirm === -1 && row.index === 0; size: 18 }
                    }
                    Rectangle {
                        visible: row.index > 0
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        height: 1
                        color: Theme.line
                    }
                }
            }
        }
    }

    Card {
        Layout.fillWidth: true
        implicitHeight: tipRow.implicitHeight + 40
        RowLayout {
            id: tipRow
            width: parent.width
            spacing: 14
            KIcon { name: "state-information-symbolic"; size: 22; color: Theme.info; Layout.alignment: Qt.AlignTop }
            Text {
                text: "If Klevix does not start after an update, choose “Klevix snapshots” in the boot menu, start the snapshot from before the update, then come back here and choose Go back."
                color: Theme.textMuted
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }
    }
}
