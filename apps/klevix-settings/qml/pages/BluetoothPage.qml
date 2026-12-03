// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Bluetooth: pairing and managing devices (KDE's Bluetooth page).

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    title: "Bluetooth"
    subtitle: "Headphones, mice, keyboards and game controllers"
    headerActions: SettingsSearch {}

    PageIntro {
        iconName: "preferences-system-bluetooth-symbolic"
        title: "Bluetooth devices"
        text: "Put the device in pairing mode, then add it here. Paired devices connect again on their own."
        actionText: "Add a device"
        actionIcon: "list-add-symbolic"
        onAction: Desktop.openSettings("kcm_bluetooth")
    }

    RowGroup {
        KcmRow {
            module: "kcm_bluetooth"
            title: "Paired devices"
            description: "Connect, disconnect, rename or forget a device"
            iconName: "audio-headphones-symbolic"
        }
        KcmRow {
            module: "kcm_bluetooth"
            title: "Game controllers"
            description: "Pair a controller the same way as any other device"
            iconName: "input-gamepad-symbolic"
        }
        KcmRow {
            module: "kcm_bluetooth"
            title: "Bluetooth on or off"
            description: "Turn Bluetooth off to save power when you don't use it"
            iconName: "preferences-system-bluetooth-symbolic"
            last: true
        }
    }
}
