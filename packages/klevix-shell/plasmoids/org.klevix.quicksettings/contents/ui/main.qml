// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Quick settings and notifications in one panel: wifi, Bluetooth, sound,
// brightness, night light, hotspot, Do Not Disturb, power profile, game mode,
// and the notification history underneath.

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as NotificationManager

PlasmoidItem {
    id: root

    readonly property color spark: "#FF7A2F"
    property bool wifiOn: false
    property bool bluetoothOn: false
    property bool hasWifi: false
    property bool muted: false
    property int volume: 50
    property int brightness: -1
    property int brightnessMax: 0
    property string profile: ""
    property var outputs: []

    preferredRepresentation: compactRepresentation
    toolTipMainText: "Quick settings"
    toolTipSubText: "Network, sound, power and notifications"

    onExpandedChanged: () => { if (root.expanded) refresh() }

    // Runs a command; the callback gets its standard output.
    P5Support.DataSource {
        id: exec
        engine: "executable"
        property var callbacks: ({})
        function run(command, callback) {
            if (callback) callbacks[command] = callback
            connectSource(command)
        }
        onNewData: (source, data) => {
            const cb = callbacks[source]
            delete callbacks[source]
            disconnectSource(source)
            if (cb) cb(data.stdout || "")
        }
    }

    function shortcut(component, name) {
        exec.run("dbus-send --session --type=method_call --dest=org.kde.kglobalaccel /component/" + component
                 + " org.kde.kglobalaccel.Component.invokeShortcut string:'" + name + "'")
    }

    function refresh() {
        exec.run("nmcli -t -f WIFI radio", out => root.wifiOn = out.trim() === "enabled")
        exec.run("nmcli -t -f TYPE device", out => root.hasWifi = out.split("\n").indexOf("wifi") >= 0)
        exec.run("rfkill -n -o SOFT list bluetooth", out => root.bluetoothOn = out.indexOf("unblocked") >= 0)
        exec.run("pactl get-sink-volume @DEFAULT_SINK@", out => {
            const m = out.match(/(\d+)%/)
            if (m) root.volume = parseInt(m[1])
        })
        exec.run("pactl get-sink-mute @DEFAULT_SINK@", out => root.muted = out.indexOf("yes") >= 0)
        exec.run("pactl list short sinks", out => {
            const list = []
            for (const line of out.split("\n")) {
                const f = line.split("\t")
                if (f.length > 1) list.push({ name: f[1], label: f[1].replace(/^alsa_output\./, "").replace(/[._-]/g, " ") })
            }
            root.outputs = list
        })
        exec.run("powerprofilesctl get", out => root.profile = out.trim())
        exec.run("dbus-send --session --print-reply=literal --dest=org.kde.Solid.PowerManagement"
                 + " /org/kde/Solid/PowerManagement/Actions/BrightnessControl"
                 + " org.kde.Solid.PowerManagement.Actions.BrightnessControl.brightnessMax", out => {
            const n = parseInt(out.replace(/[^0-9]/g, ""))
            root.brightnessMax = isNaN(n) ? 0 : n
        })
        exec.run("dbus-send --session --print-reply=literal --dest=org.kde.Solid.PowerManagement"
                 + " /org/kde/Solid/PowerManagement/Actions/BrightnessControl"
                 + " org.kde.Solid.PowerManagement.Actions.BrightnessControl.brightness", out => {
            const n = parseInt(out.replace(/[^0-9]/g, ""))
            root.brightness = isNaN(n) ? -1 : n
        })
    }

    // --- Taskbar button --------------------------------------------------------------------

    compactRepresentation: MouseArea {
        id: button
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded
        Layout.minimumWidth: icons.implicitWidth + Kirigami.Units.smallSpacing * 2
        Accessible.name: "Quick settings"
        Accessible.role: Accessible.Button
        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: Kirigami.Units.cornerRadius * 2
            color: Kirigami.Theme.textColor
            opacity: button.containsMouse || root.expanded ? 0.12 : 0
        }
        RowLayout {
            id: icons
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon { source: root.wifiOn ? "network-wireless-symbolic" : "network-wired-symbolic"; Layout.preferredWidth: Kirigami.Units.iconSizes.small; Layout.preferredHeight: Layout.preferredWidth }
            Kirigami.Icon { source: root.muted ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic"; Layout.preferredWidth: Kirigami.Units.iconSizes.small; Layout.preferredHeight: Layout.preferredWidth }
            Kirigami.Icon { source: "notification-active-symbolic"; Layout.preferredWidth: Kirigami.Units.iconSizes.small; Layout.preferredHeight: Layout.preferredWidth; visible: notifications.count > 0 }
        }
        Component.onCompleted: root.refresh()
    }

    // --- The panel -------------------------------------------------------------------------

    // A plain item as the popup's root: Plasma sizes the popup from its Layout hints.
    fullRepresentation: Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 24
        Layout.preferredHeight: Kirigami.Units.gridUnit * 34
        Layout.minimumWidth: Kirigami.Units.gridUnit * 20
        Layout.minimumHeight: Kirigami.Units.gridUnit * 24

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing

            GridLayout {
                Layout.fillWidth: true
                columns: 3
                uniformCellWidths: true
                columnSpacing: Kirigami.Units.smallSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                Tile {
                    text: "Wifi"; iconName: "network-wireless"; on: root.wifiOn
                    onSwitched: { exec.run("nmcli radio wifi " + (root.wifiOn ? "off" : "on")); root.wifiOn = !root.wifiOn }
                }
                Tile {
                    text: "Bluetooth"; iconName: "preferences-system-bluetooth"; on: root.bluetoothOn
                    onSwitched: { exec.run("rfkill " + (root.bluetoothOn ? "block" : "unblock") + " bluetooth"); root.bluetoothOn = !root.bluetoothOn }
                }
                Tile {
                    text: "Do not disturb"; iconName: "notifications-disabled"; on: notificationSettings.notificationsInhibitedByApplication || notificationSettings.notificationsInhibitedUntil > new Date()
                    onSwitched: root.shortcut("plasmashell", "toggle do not disturb")
                }
                Tile { text: "Night light"; iconName: "redshift-status-on"; on: false; momentary: true; onSwitched: root.shortcut("kwin", "Toggle Night Color") }
                Tile {
                    text: "Hotspot"; iconName: "network-wireless-hotspot"; on: false; momentary: true; visible: root.hasWifi
                    onSwitched: exec.run("nmcli device wifi hotspot ssid klevix-hotspot")
                }
                Tile {
                    text: "Game mode"; iconName: "input-gaming"; on: root.profile === "performance"
                    onSwitched: exec.run("klevix profile " + (root.profile === "performance" ? "auto" : "gaming"), () => root.refresh())
                }
            }

            // Power profile.
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                PC3.Label { text: "Power"; Layout.preferredWidth: Kirigami.Units.gridUnit * 5 }
                Repeater {
                    model: [{ id: "performance", label: "Gaming" }, { id: "balanced", label: "Efficient" }, { id: "power-saver", label: "Quiet" }]
                    PC3.Button {
                        Layout.fillWidth: true
                        text: modelData.label
                        checkable: true
                        checked: root.profile === modelData.id
                        onClicked: exec.run("powerprofilesctl set " + modelData.id, () => root.refresh())
                    }
                }
            }

            // Sound: volume, mute, output.
            RowLayout {
                Layout.fillWidth: true
                PC3.ToolButton {
                    icon.name: root.muted ? "audio-volume-muted" : "audio-volume-high"
                    onClicked: { exec.run("pactl set-sink-mute @DEFAULT_SINK@ toggle"); root.muted = !root.muted }
                    Accessible.name: root.muted ? "Unmute" : "Mute"
                }
                PC3.Slider {
                    Layout.fillWidth: true
                    from: 0; to: 100; stepSize: 1
                    value: root.volume
                    onMoved: exec.run("pactl set-sink-volume @DEFAULT_SINK@ " + Math.round(value) + "%")
                    Accessible.name: "Volume"
                }
                PC3.Label { text: root.volume + "%"; Layout.preferredWidth: Kirigami.Units.gridUnit * 2.5 }
            }
            PC3.ComboBox {
                Layout.fillWidth: true
                visible: root.outputs.length > 1
                model: root.outputs
                textRole: "label"
                onActivated: index => exec.run("pactl set-default-sink " + root.outputs[index].name)
                Accessible.name: "Sound output"
            }
            PC3.Button {
                Layout.fillWidth: true
                text: "Volume per app…"
                icon.name: "audio-card"
                flat: true
                onClicked: { root.expanded = false; exec.run("systemsettings kcm_pulseaudio") }
            }

            // Brightness (laptops and external screens that support it).
            RowLayout {
                Layout.fillWidth: true
                visible: root.brightnessMax > 0
                Kirigami.Icon { source: "brightness-high"; Layout.preferredWidth: Kirigami.Units.iconSizes.small; Layout.preferredHeight: Layout.preferredWidth }
                PC3.Slider {
                    Layout.fillWidth: true
                    from: 1; to: root.brightnessMax
                    // Follows the current brightness until the user moves it (then the binding ends).
                    value: root.brightness > 0 ? root.brightness : root.brightnessMax
                    onMoved: exec.run("dbus-send --session --type=method_call --dest=org.kde.Solid.PowerManagement"
                                      + " /org/kde/Solid/PowerManagement/Actions/BrightnessControl"
                                      + " org.kde.Solid.PowerManagement.Actions.BrightnessControl.setBrightness int32:" + Math.round(value))
                    Accessible.name: "Brightness"
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            // Notifications.
            RowLayout {
                Layout.fillWidth: true
                Kirigami.Heading { text: "Notifications"; level: 4; Layout.fillWidth: true }
                PC3.Button { text: "Clear all"; flat: true; visible: notifications.count > 0; onClicked: notifications.clear(NotificationManager.Notifications.ClearExpired) }
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: Kirigami.Units.smallSpacing
                model: notifications
                PC3.Label {
                    anchors.centerIn: parent
                    visible: parent.count === 0
                    text: "No notifications"
                    opacity: 0.6
                }
                delegate: Rectangle {
                    width: ListView.view.width
                    height: body.implicitHeight + Kirigami.Units.largeSpacing * 2
                    radius: Kirigami.Units.cornerRadius * 3
                    color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05)
                    ColumnLayout {
                        id: body
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.largeSpacing
                        spacing: 2
                        PC3.Label { text: model.applicationName || ""; opacity: 0.7; font: Kirigami.Theme.smallFont }
                        PC3.Label { text: model.summary || ""; font.weight: Font.DemiBold; Layout.fillWidth: true; wrapMode: Text.WordWrap }
                        PC3.Label { text: model.body || ""; Layout.fillWidth: true; wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight; textFormat: Text.StyledText }
                    }
                }
            }
        }
    }

    NotificationManager.Notifications {
        id: notifications
        showExpired: true
        showDismissed: true
        showJobs: false
        groupMode: NotificationManager.Notifications.GroupDisabled
        sortMode: NotificationManager.Notifications.SortByDate
        sortOrder: Qt.DescendingOrder
    }
    NotificationManager.Settings { id: notificationSettings }

    component Tile: PC3.Button {
        id: tile
        property string iconName: ""
        property bool on: false
        property bool momentary: false
        signal switched()
        Layout.fillWidth: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 3.6
        display: PC3.AbstractButton.TextUnderIcon
        icon.name: iconName
        checkable: !momentary
        checked: on
        onClicked: switched()
        Accessible.name: text + (momentary ? "" : (on ? ", on" : ", off"))
    }
}
