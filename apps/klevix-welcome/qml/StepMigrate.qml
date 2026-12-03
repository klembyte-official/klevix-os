// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// After Apps, when there is a Windows drive on this computer (or the step is
// opened with --page migrate): offer to bring the files over. The copy itself
// is in Klevix Settings (Move from Windows), so it carries on after Welcome.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

FocusScope {
    id: step

    readonly property var things: [
        { icon: "folder-documents-symbolic", title: "Documents and desktop", text: "Everything in your Windows folders" },
        { icon: "folder-pictures-symbolic", title: "Pictures, music and videos", text: "Including what OneDrive kept on the drive" },
        { icon: "bookmarks-symbolic", title: "Browser bookmarks", text: "From Chrome, Edge, Brave and Firefox" },
        { icon: "draw-brush-symbolic", title: "Your wallpaper", text: "So your desktop feels like yours" }
    ]

    function driveText(d) {
        const name = d.label.length ? d.label : "Windows drive"
        return name + (d.size > 0 ? " · " + Desktop.formatBytes(d.size) : "") + (d.locked ? " · locked with BitLocker" : "")
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 14
        spacing: 0

        StepHeader {
            title: "Coming from Windows?"
            subtitle: Wizard.windowsDrives.length
                      ? "There's a Windows drive on this computer. Bring your files over in a few clicks; Windows itself is only read, never changed."
                      : "Bring your files over from Windows, a backup or a USB drive. Windows itself is only read, never changed."
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.topMargin: 22
            columns: 2
            rowSpacing: 10
            columnSpacing: 10

            Repeater {
                model: step.things
                delegate: Rectangle {
                    id: thing
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 72
                    radius: Theme.radius
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.line
                    Accessible.role: Accessible.StaticText
                    Accessible.name: modelData.title + ". " + modelData.text

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 14
                        Rectangle {
                            Layout.preferredWidth: 40
                            Layout.preferredHeight: 40
                            radius: 12
                            color: Theme.accentSoft
                            KIcon {
                                anchors.centerIn: parent
                                name: thing.modelData.icon
                                size: 20
                                color: Theme.accent
                            }
                        }
                        ColumnLayout {
                            spacing: 2
                            Layout.fillWidth: true
                            Text {
                                text: thing.modelData.title
                                color: Theme.text
                                font.pixelSize: Theme.textBody + 1
                                font.weight: Font.DemiBold
                                Layout.fillWidth: true
                            }
                            Text {
                                text: thing.modelData.text
                                color: Theme.textMuted
                                font.pixelSize: Theme.textBody
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }
                }
            }
        }

        Card {
            Layout.fillWidth: true
            Layout.topMargin: 16
            implicitHeight: action.implicitHeight + padding * 2
            padding: 18
            border.color: Wizard.migrateStarted ? Theme.line : Theme.accentLine

            RowLayout {
                id: action
                width: parent.width
                spacing: 16

                ColumnLayout {
                    spacing: 4
                    Layout.fillWidth: true
                    Text {
                        text: Wizard.migrateStarted ? "Settings is open on Move from Windows"
                                                    : "Pick what to bring, then start copying"
                        color: Theme.text
                        font.pixelSize: Theme.textLarge
                        font.weight: Font.DemiBold
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Text {
                        text: Wizard.migrateStarted
                              ? "Choose your Windows user and what to copy there. You can carry on here meanwhile; the copy keeps going in the background."
                              : "Your files go into your own Documents, Pictures and other folders. Nothing you already have is replaced."
                        color: Theme.textMuted
                        font.pixelSize: Theme.textBody
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Repeater {
                        model: Wizard.windowsDrives
                        delegate: RowLayout {
                            required property var modelData
                            spacing: 8
                            Layout.topMargin: 4
                            KIcon {
                                name: modelData.locked ? "object-locked-symbolic" : "drive-harddisk-symbolic"
                                size: 14
                                color: modelData.locked ? Theme.warning : Theme.textFaint
                            }
                            Text {
                                text: step.driveText(modelData)
                                color: Theme.textMuted
                                font.pixelSize: Theme.textBody - 1
                                Layout.fillWidth: true
                            }
                        }
                    }
                }

                KButton {
                    kind: Wizard.migrateStarted ? "secondary" : "primary"
                    text: Wizard.migrateStarted ? "Open again" : "Bring my files over"
                    iconName: "document-import-symbolic"
                    implicitHeight: 42
                    leftPadding: 22
                    rightPadding: 22
                    Layout.alignment: Qt.AlignVCenter
                    onClicked: Wizard.openMigrate()
                }
            }
        }

        RowLayout {
            Layout.topMargin: 14
            spacing: 6
            KIcon {
                name: "security-high-symbolic"
                size: 14
                color: Theme.textFaint
            }
            Text {
                text: "Everything is copied on this computer; nothing is sent anywhere. You can do this later in Settings."
                color: Theme.textMuted
                font.pixelSize: Theme.textBody - 1
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }

        Item { Layout.fillHeight: true }
    }
}
