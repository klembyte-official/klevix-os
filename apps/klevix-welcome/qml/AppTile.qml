// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// One app in the Apps step: icon, name, what it is, and a check mark. The
// whole tile toggles. Apps that are already there say so instead.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Rectangle {
    id: tile

    property string appId: ""
    property string name: ""
    property string kind: ""
    property string iconUrl: ""
    property bool checked: false
    // "", "installed", "queued", "installing", "done" or "failed"
    property string status: ""
    readonly property bool locked: status === "installed" || status === "done" || status === "installing"
    signal toggled()

    implicitHeight: 68
    radius: Theme.radius
    color: checked && !locked ? Theme.wash(Theme.accent, Theme.dark ? 0.08 : 0.06)
         : mouse.containsMouse && !locked ? Theme.surfaceHover : Theme.surface
    border.width: activeFocus ? 2 : 1
    border.color: activeFocus ? Theme.accent : checked && !locked ? Theme.accentLine : Theme.line
    activeFocusOnTab: true
    Behavior on color { ColorAnimation { duration: Theme.fast } }

    Accessible.role: Accessible.CheckBox
    Accessible.name: name + ", " + kind
    Accessible.checkable: !locked
    Accessible.checked: checked || locked
    Accessible.description: statusText.text
    Keys.onSpacePressed: if (!locked) toggled()

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: tile.locked ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: if (!tile.locked) tile.toggled()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 12

        AppIcon {
            size: 38
            source: tile.iconUrl
            name: tile.name
        }

        ColumnLayout {
            spacing: 1
            Layout.fillWidth: true
            Text {
                text: tile.name
                color: Theme.text
                font.pixelSize: Theme.textBody + 1
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Text {
                id: statusText
                text: tile.status === "installed" || tile.status === "done" ? "Installed"
                    : tile.status === "installing" ? "Installing…"
                    : tile.status === "failed" ? "Not installed, try again" : tile.kind
                color: tile.status === "installed" || tile.status === "done" ? Theme.good
                     : tile.status === "failed" ? Theme.warning : Theme.textMuted
                font.pixelSize: Theme.textSmall + 1
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        // Check mark
        Rectangle {
            width: 22
            height: 22
            radius: 11
            visible: tile.status !== "installing"
            color: tile.locked ? Theme.wash(Theme.good, 0.18) : tile.checked ? Theme.accent : "transparent"
            border.width: tile.checked || tile.locked ? 0 : 1.5
            border.color: Theme.lineStrong
            Behavior on color { ColorAnimation { duration: Theme.fast } }
            KIcon {
                anchors.centerIn: parent
                visible: tile.checked || tile.locked
                name: "object-select-symbolic"
                size: 13
                color: tile.locked ? Theme.good : Theme.onAccent
            }
        }
        Spinner {
            visible: tile.status === "installing"
            size: 20
        }
    }
}
