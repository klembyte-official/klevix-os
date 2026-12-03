// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Appearance: dark or light, the accent colour and lite mode. Colours are
// your own (they run as you); lite mode is for every user (administrator).

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import org.klevix.ui

Page {
    id: page

    title: "Appearance"
    subtitle: "Colours, mode and how light Klevix feels"
    headerActions: SettingsSearch {}

    property bool liteOn: Desktop.lite
    property string pendingAccent: ""

    Cli { id: themeCli }
    Cli {
        id: liteCli
        onSucceeded: page.liteOn = !page.liteOn
    }

    RowGroup {
        SettingRow {
            title: "Mode"
            description: "Klevix is dark by default. Light mode suits bright rooms."
            iconName: "contrast-symbolic"
            Segmented {
                enabled: !themeCli.running
                opacity: enabled ? 1 : 0.6
                model: [
                    { value: "dark", label: "Dark", icon: "weather-clear-night-symbolic" },
                    { value: "light", label: "Light", icon: "weather-clear-symbolic" }
                ]
                value: Theme.dark ? "dark" : "light"
                Accessible.name: "Mode"
                onActivated: v => {
                    if (v !== value) themeCli.run(["theme", "--" + v])
                }
            }
        }

        // Accent colour: a row of swatches under the title.
        Item {
            Layout.fillWidth: true
            implicitHeight: accentColumn.implicitHeight + 32

            ColumnLayout {
                id: accentColumn
                x: 16
                y: 16
                width: parent.width - 32
                spacing: 16

                RowLayout {
                    spacing: 14
                    Layout.fillWidth: true
                    KIcon {
                        name: "color-picker-symbolic"
                        size: 20
                        color: Theme.textMuted
                    }
                    ColumnLayout {
                        spacing: 2
                        Layout.fillWidth: true
                        Text {
                            text: "Accent colour"
                            color: Theme.text
                            font.pixelSize: Theme.textBody + 1
                            font.weight: Font.Medium
                            Layout.fillWidth: true
                        }
                        Text {
                            text: "Buttons, switches, highlights and the selection"
                            color: Theme.textMuted
                            font.pixelSize: Theme.textBody - 1
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                    }
                    Spinner {
                        visible: themeCli.running && page.pendingAccent.length > 0
                        size: 16
                    }
                    Text {
                        text: Router.accentName(Theme.accent)
                        color: Theme.textMuted
                        font.pixelSize: Theme.textBody
                        font.weight: Font.Medium
                    }
                }

                Flow {
                    spacing: 10
                    Layout.fillWidth: true
                    Layout.leftMargin: 34
                    Layout.bottomMargin: 2

                    Repeater {
                        model: Router.accents
                        delegate: Item {
                            id: swatch
                            required property var modelData
                            readonly property bool selected: Qt.colorEqual(Theme.accent, modelData.color)
                            width: 40
                            height: 40
                            activeFocusOnTab: true
                            enabled: !themeCli.running
                            ToolTip.visible: mouse.containsMouse
                            ToolTip.text: modelData.name
                            ToolTip.delay: 400
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: modelData.name
                            Accessible.checked: selected
                            Keys.onSpacePressed: apply()
                            Keys.onReturnPressed: apply()

                            function apply() {
                                if (selected || themeCli.running) return
                                page.pendingAccent = modelData.color
                                themeCli.run(["theme", "--accent", modelData.color])
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: "transparent"
                                border.width: 2
                                border.color: swatch.activeFocus ? Theme.text : swatch.modelData.color
                                visible: swatch.selected || swatch.activeFocus
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                width: swatch.selected || swatch.activeFocus ? 30 : (mouse.containsMouse ? 34 : 32)
                                height: width
                                radius: width / 2
                                color: swatch.modelData.color
                                Behavior on width { NumberAnimation { duration: Theme.fast } }
                                KIcon {
                                    anchors.centerIn: parent
                                    visible: swatch.selected
                                    name: "checkmark-symbolic"
                                    size: 16
                                    color: (0.299 * parent.color.r + 0.587 * parent.color.g + 0.114 * parent.color.b) > 0.6 ? "#0B0F1A" : "#FFFFFF"
                                }
                            }
                            MouseArea {
                                id: mouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: swatch.apply()
                            }
                        }
                    }
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                height: 1
                color: Theme.line
            }
        }

        SettingRow {
            last: true
            title: "Lite mode"
            description: "Turns off blur, transparency and animations so older or slower computers stay quick. For every user, from the next sign-in."
            iconName: "speedometer-symbolic"
            Spinner { visible: liteCli.running; size: 16 }
            KSwitch {
                checked: page.liteOn
                enabled: !liteCli.running
                Accessible.name: "Lite mode"
                onToggled: {
                    const wanted = checked
                    checked = Qt.binding(() => page.liteOn)
                    liteCli.run(["theme", "--lite", wanted ? "on" : "off"], true)
                }
            }
        }
    }

    SectionLabel { text: "Personalise" }

    RowGroup {
        KcmRow {
            module: "kcm_wallpaper"
            title: "Wallpaper"
            description: "The picture on your desktop"
            iconName: "folder-pictures-symbolic"
        }
        KcmRow {
            module: "kcm_fonts"
            title: "Fonts"
            description: "Typefaces and text size"
            iconName: "font-symbolic"
        }
        KcmRow {
            module: "kcm_icons"
            title: "Icons"
            description: "The icon theme for apps and files"
            iconName: "view-list-icons-symbolic"
            last: true
        }
    }
}
