// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Step 2: dark or light, and the accent colour. Applied at once.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

FocusScope {
    id: step

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 14
        spacing: 0

        StepHeader {
            title: "Make it yours"
            subtitle: "Pick a mode and a colour. They apply right away, and you can change them any time in Settings."
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 26
            spacing: 16

            Repeater {
                model: [
                    { dark: true, label: "Dark", hint: "Easy on the eyes, day and night" },
                    { dark: false, label: "Light", hint: "Bright and crisp" }
                ]
                delegate: Card {
                    id: modeCard
                    required property var modelData
                    readonly property bool chosen: Wizard.dark === modelData.dark

                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 268
                    padding: 10
                    clickable: true
                    highlighted: chosen
                    border.width: chosen ? 2 : 1
                    border.color: chosen ? Theme.accent : Theme.line
                    color: chosen ? Theme.wash(Theme.accent, Theme.dark ? 0.07 : 0.05)
                                  : (hovered ? Theme.surfaceHover : Theme.surface)
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData.label + " mode"
                    Accessible.checkable: true
                    Accessible.checked: chosen
                    onClicked: Wizard.setDark(modelData.dark)

                    DesktopPreview {
                        width: parent.width
                        height: 196
                        dark: modeCard.modelData.dark
                        accent: Wizard.accent
                    }

                    RowLayout {
                        y: 210
                        x: 6
                        width: parent.width - 12
                        spacing: 12

                        // Radio mark
                        Rectangle {
                            width: 20
                            height: 20
                            radius: 10
                            color: modeCard.chosen ? Theme.accent : "transparent"
                            border.width: modeCard.chosen ? 0 : 2
                            border.color: Theme.lineStrong
                            Rectangle {
                                anchors.centerIn: parent
                                width: 8
                                height: 8
                                radius: 4
                                color: Theme.onAccent
                                visible: modeCard.chosen
                            }
                        }
                        ColumnLayout {
                            spacing: 1
                            Layout.fillWidth: true
                            Text {
                                text: modeCard.modelData.label
                                color: Theme.text
                                font.pixelSize: Theme.textLarge
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: modeCard.modelData.hint
                                color: Theme.textMuted
                                font.pixelSize: Theme.textBody - 1
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 28
            spacing: 6

            Text {
                text: "Accent colour"
                color: Theme.text
                font.pixelSize: Theme.textLarge
                font.weight: Font.DemiBold
                Accessible.role: Accessible.Heading
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                width: 8
                height: 8
                radius: 4
                color: Wizard.accent
            }
            Text {
                text: Wizard.accentName
                color: Theme.textMuted
                font.pixelSize: Theme.textBody
                Layout.leftMargin: 2
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 12
            Layout.leftMargin: -4
            spacing: 10
            Accessible.role: Accessible.Grouping
            Accessible.name: "Accent colour"

            Repeater {
                model: Wizard.accents
                delegate: Swatch {
                    required property var modelData
                    tint: modelData.hex
                    name: modelData.name
                    selected: Qt.colorEqual(Wizard.accent, modelData.hex)
                    onPicked: Wizard.setAccent(modelData.hex)
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }
}
