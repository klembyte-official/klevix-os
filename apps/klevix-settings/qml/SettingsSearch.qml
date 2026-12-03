// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// "Find a setting": searches every page and opens the one picked. Arrow keys
// move through the results, Enter opens, Escape clears. Ctrl+F focuses it.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import org.klevix.ui

KTextField {
    id: field

    property var results: []
    property int highlighted: 0

    implicitWidth: 260
    iconName: "edit-find-symbolic"
    placeholderText: "Find a setting"
    Accessible.role: Accessible.EditableText
    Accessible.name: "Find a setting"
    Accessible.description: "Type to search all settings"

    onTextChanged: {
        results = Router.search(text)
        highlighted = 0
        if (text.trim().length) popup.open()
        else popup.close()
    }
    onActiveFocusChanged: if (activeFocus && text.trim().length) popup.open()

    function choose(i) {
        if (i < 0 || i >= results.length) return
        const key = results[i].page
        popup.close()
        clear()
        Router.open(key)
    }

    Keys.onDownPressed: highlighted = Math.min(results.length - 1, highlighted + 1)
    Keys.onUpPressed: highlighted = Math.max(0, highlighted - 1)
    Keys.onReturnPressed: choose(highlighted)
    Keys.onEnterPressed: choose(highlighted)
    Keys.onEscapePressed: event => {
        if (text.length) { clear(); event.accepted = true }
        else { focus = false; event.accepted = false }
    }

    Connections {
        target: Router
        function onFocusSearch() { field.forceActiveFocus(); field.selectAll() }
    }

    Popup {
        id: popup
        y: field.height + 6
        x: field.width - width
        width: 340
        padding: 6
        focus: false
        modal: false
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

        background: Rectangle {
            radius: Theme.radius
            color: Theme.dark ? "#1B2234" : "#FFFFFF"
            border.width: 1
            border.color: Theme.lineStrong
        }

        contentItem: ColumnLayout {
            spacing: 2

            Text {
                visible: field.results.length === 0
                text: "No settings match “" + field.text.trim() + "”"
                color: Theme.textMuted
                font.pixelSize: Theme.textBody
                elide: Text.ElideRight
                Layout.fillWidth: true
                Layout.margins: 12
            }

            Repeater {
                model: field.results
                delegate: Rectangle {
                    id: result
                    required property var modelData
                    required property int index
                    readonly property bool current: field.highlighted === index
                    Layout.fillWidth: true
                    implicitHeight: 48
                    radius: Theme.radiusSmall
                    color: current ? Theme.accentSoft : hover.containsMouse ? Theme.surfaceHover : "transparent"
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData.title + ", in " + modelData.pageLabel
                    Accessible.selected: current

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 12
                        KIcon {
                            name: result.modelData.icon
                            size: 18
                            color: result.current ? Theme.accent : Theme.textMuted
                        }
                        ColumnLayout {
                            spacing: 1
                            Layout.fillWidth: true
                            Text {
                                text: result.modelData.title
                                color: Theme.text
                                font.pixelSize: Theme.textBody
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                text: result.modelData.pageLabel
                                color: Theme.textMuted
                                font.pixelSize: Theme.textSmall
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }
                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: field.highlighted = result.index
                        onClicked: field.choose(result.index)
                    }
                }
            }
        }
    }
}
