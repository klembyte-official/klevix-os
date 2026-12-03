// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
// Task View: opens KWin's overview of all windows and desktops.

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    toolTipMainText: "Task View"
    toolTipSubText: "All open windows and desktops (Meta+Tab)"

    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: source => disconnectSource(source)
    }

    fullRepresentation: MouseArea {
        id: button
        Layout.minimumWidth: Kirigami.Units.iconSizes.medium
        Layout.preferredWidth: height
        hoverEnabled: true
        Accessible.name: "Task View"
        Accessible.role: Accessible.Button
        onClicked: exec.connectSource("dbus-send --session --type=method_call --dest=org.kde.kglobalaccel"
                                      + " /component/kwin org.kde.kglobalaccel.Component.invokeShortcut string:Overview")
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height)
            height: width
            radius: Kirigami.Units.cornerRadius * 2
            color: Kirigami.Theme.textColor
            opacity: button.containsMouse ? 0.12 : 0
        }
        Kirigami.Icon {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height) * 0.6
            height: width
            source: "view-app-grid-symbolic"
        }
    }
}
