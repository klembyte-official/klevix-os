// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Step 6: a few shortcuts worth knowing, and the app installs if any.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

FocusScope {
    id: step

    readonly property var tips: [
        { keys: ["Super"], title: "Open Start", text: "Search apps, files and settings" },
        { keys: ["Super", "E"], title: "Files", text: "Your documents, photos and drives" },
        { keys: ["Super", "I"], title: "Settings", text: "Everything about your computer" },
        { keys: ["Ctrl", "Shift", "Esc"], title: "Performance", text: "What is running, in Klevix Center" },
        { keys: ["Super", "Shift", "S"], title: "Screenshot", text: "Capture all or part of the screen" },
        { keys: ["Super", "Z"], title: "Snap layouts", text: "Arrange windows side by side" }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 14
        spacing: 0

        StepHeader {
            title: "You are all set, " + Wizard.firstName
            subtitle: "A few shortcuts to get you going. Super is the key with the logo, next to Ctrl."
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.topMargin: 22
            columns: 3
            rowSpacing: 10
            columnSpacing: 10

            Repeater {
                model: step.tips
                delegate: Rectangle {
                    id: tip
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 104
                    radius: Theme.radius
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.line
                    Accessible.role: Accessible.StaticText
                    Accessible.name: modelData.title + ": " + modelData.keys.join(" + ") + ". " + modelData.text

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 0
                        Row {
                            spacing: 4
                            Repeater {
                                model: tip.modelData.keys
                                delegate: KeyCap {
                                    required property string modelData
                                    text: modelData
                                }
                            }
                        }
                        Item { Layout.fillHeight: true }
                        Text {
                            text: tip.modelData.title
                            color: Theme.text
                            font.pixelSize: Theme.textBody + 1
                            font.weight: Font.DemiBold
                            Layout.fillWidth: true
                        }
                        Text {
                            text: tip.modelData.text
                            color: Theme.textMuted
                            font.pixelSize: Theme.textBody - 1
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.topMargin: 1
                        }
                    }
                }
            }
        }

        InstallList {
            visible: Wizard.installs.count > 0
            Layout.fillWidth: true
            Layout.topMargin: 14
        }

        Item { Layout.fillHeight: true }
    }
}
