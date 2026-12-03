// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The layout every Klevix app with pages shares: a translucent sidebar with
// the app name and its pages, and the open page beside it. Only the open
// page is loaded (pages cost no memory until they are opened). On a narrow
// window the sidebar shrinks to icons.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Item {
    id: shell

    property string appName: ""
    property string appSubtitle: ""
    // [{ key, label, icon, source, bottom (optional), badge (optional) }]
    property var pages: []
    property string current: pages.length ? pages[0].key : ""
    property var pageProperties: ({})
    readonly property bool compact: width < 900
    readonly property var currentEntry: {
        for (let i = 0; i < pages.length; i++)
            if (pages[i].key === current) return pages[i]
        return pages.length ? pages[0] : null
    }
    readonly property Item currentItem: loader.item
    property alias sidebarFooter: footerSlot.data
    signal navigated(string key)

    // Asks the app to open a page. The app binds `current` to its own page
    // property and updates it in onNavigated, so that binding (and --page from
    // a second start) keeps working; assigning `current` here would break it.
    function go(key) {
        if (key !== current)
            navigated(key)
    }

    Keys.onPressed: event => {
        if ((event.modifiers & Qt.ControlModifier) && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
            const top = pages.filter(p => !p.bottom)
            const i = event.key - Qt.Key_1
            if (i < top.length) { go(top[i].key); event.accepted = true }
        }
    }

    Rectangle {
        id: sidebar
        width: shell.compact ? 72 : 252
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        color: Theme.sidebar
        Behavior on width { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.right: parent.right
            width: 1
            height: parent.height
            color: Theme.line
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            anchors.topMargin: 18
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: shell.compact ? 8 : 10
                Layout.bottomMargin: 18
                spacing: 12
                Image {
                    source: Theme.dark ? "qrc:/qt/qml/org/klevix/ui/assets/klevix-mark.svg"
                                       : "qrc:/qt/qml/org/klevix/ui/assets/klevix-mark-ember.svg"
                    sourceSize: Qt.size(64, 64)
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    fillMode: Image.PreserveAspectFit
                }
                ColumnLayout {
                    visible: !shell.compact
                    spacing: 0
                    Layout.fillWidth: true
                    Text {
                        text: shell.appName
                        color: Theme.text
                        font.family: Theme.display
                        font.pixelSize: Theme.titleSmall
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Text {
                        visible: shell.appSubtitle.length > 0
                        text: shell.appSubtitle
                        color: Theme.textMuted
                        font.pixelSize: Theme.textSmall
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            Repeater {
                model: shell.pages.filter(p => !p.bottom)
                delegate: NavItem {
                    required property var modelData
                    Layout.fillWidth: true
                    label: modelData.label
                    iconName: modelData.icon
                    badge: modelData.badge || ""
                    compact: shell.compact
                    selected: shell.current === modelData.key
                    onClicked: shell.go(modelData.key)
                }
            }

            Item { Layout.fillHeight: true }

            Item {
                id: footerSlot
                Layout.fillWidth: true
                implicitHeight: childrenRect.height
                visible: !shell.compact
            }

            Repeater {
                model: shell.pages.filter(p => p.bottom)
                delegate: NavItem {
                    required property var modelData
                    Layout.fillWidth: true
                    label: modelData.label
                    iconName: modelData.icon
                    compact: shell.compact
                    selected: shell.current === modelData.key
                    onClicked: shell.go(modelData.key)
                }
            }
        }
    }

    Item {
        id: content
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        clip: true

        Loader {
            id: loader
            anchors.fill: parent
            source: shell.currentEntry ? shell.currentEntry.source : ""
            onLoaded: {
                for (const k in shell.pageProperties)
                    if (k in item) item[k] = shell.pageProperties[k]
                if (Theme.normal > 0) enter.restart()
            }
            ParallelAnimation {
                id: enter
                NumberAnimation { target: loader.item; property: "opacity"; from: 0; to: 1; duration: Theme.slow; easing.type: Easing.OutCubic }
                NumberAnimation { target: loader.item; property: "y"; from: 14; to: 0; duration: Theme.slow; easing.type: Easing.OutCubic }
            }
        }
    }

    Toast {
        anchors.horizontalCenter: content.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
    }
}
