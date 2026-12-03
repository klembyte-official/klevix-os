// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Sound: speakers, microphone and app volumes (KDE's audio page).

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

Page {
    title: "Sound"
    subtitle: "Speakers, headphones and microphones"
    headerActions: SettingsSearch {}

    PageIntro {
        iconName: "audio-volume-high-symbolic"
        title: "Sound devices"
        text: "Pick where sound plays and which microphone listens. The volume is also in the panel, next to the clock."
        actionText: "Open sound settings"
        onAction: Desktop.openSettings("kcm_pulseaudio")
    }

    RowGroup {
        KcmRow {
            module: "kcm_pulseaudio"
            title: "Output"
            description: "Speakers, headphones and HDMI or DisplayPort audio"
            iconName: "audio-speakers-symbolic"
        }
        KcmRow {
            module: "kcm_pulseaudio"
            title: "Input"
            description: "Microphones and their volume"
            iconName: "audio-input-microphone-symbolic"
        }
        KcmRow {
            module: "kcm_pulseaudio"
            title: "App volumes"
            description: "A separate volume for each app that plays sound"
            iconName: "audio-card-symbolic"
            last: true
        }
    }

    SectionLabel { text: "Related" }

    RowGroup {
        KcmRow {
            module: "kcm_notifications"
            title: "Notifications"
            description: "Notification sounds, pop-ups and do not disturb"
            iconName: "notifications-symbolic"
            last: true
        }
    }
}
