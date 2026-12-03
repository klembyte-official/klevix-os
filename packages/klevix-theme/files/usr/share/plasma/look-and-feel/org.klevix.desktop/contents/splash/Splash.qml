// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The splash between signing in and the desktop: the login screen's light
// and logo at exactly the same spot (see the SDDM theme), so signing in
// looks like one continuous screen, with a thin progress line in Spark
// Orange under the logo. ksplashqml sets `stage` (1 to 6) as Plasma starts.
// The images are copied in by the package's prepare script.

import QtQuick

Rectangle {
    id: root

    property int stage

    color: "#0B0F1A"

    // Same geometry as the login screen (composed at 2560x1440: logo centred,
    // 12 % of the width, at 30 % of the height).
    readonly property real bgScale: Math.max(width / 2560, height / 1440)
    readonly property real bgOffsetY: (1440 * bgScale - height) / 2
    readonly property real logoWidth: 2560 * 0.12 * bgScale
    readonly property real logoCentreY: 1440 * 0.3 * bgScale - bgOffsetY

    Image {
        anchors.fill: parent
        source: "images/background.png"
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        smooth: true
    }

    Image {
        id: logo
        source: "images/klevix-logo-stacked-on-dark.svg"
        width: root.logoWidth
        height: width * 354.1 / 314.6
        x: (root.width - width) / 2
        y: root.logoCentreY - height / 2
        sourceSize.width: width * 2
        fillMode: Image.PreserveAspectFit
        smooth: true
    }

    // Progress: a short track under the logo that fills as Plasma starts.
    Rectangle {
        id: track
        width: root.logoWidth * 0.8
        height: 4
        radius: 2
        x: (root.width - width) / 2
        y: logo.y + logo.height + 48 * root.bgScale + 24
        color: Qt.rgba(1, 1, 1, 0.08)

        Rectangle {
            height: parent.height
            radius: parent.radius
            width: parent.width * Math.min(1, Math.max(0.08, root.stage / 6))
            color: "#FF7A2F"
            Behavior on width {
                NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
            }
        }
    }
}
