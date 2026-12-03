// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// The Klevix design tokens: brand colours, type, radii and motion. Dark by
// default; follows the desktop's dark or light choice, accent colour and
// lite mode live.

pragma Singleton

import QtQuick
import org.klevix.ui

QtObject {
    readonly property bool dark: Desktop.dark
    readonly property bool lite: Desktop.lite
    readonly property color accent: Desktop.accent
    // Text on an accent fill: dark on bright accents, white on deep ones.
    readonly property color onAccent: (0.299 * accent.r + 0.587 * accent.g + 0.114 * accent.b) > 0.6 ? "#0B0F1A" : "#FFFFFF"

    // Brand
    readonly property color spark: "#FF7A2F"
    readonly property color ember: "#E2581A"
    readonly property color night: "#0B0F1A"
    readonly property color nightRaised: "#151B2B"
    readonly property color mist: "#F5F7FB"

    // Surfaces
    readonly property color background: dark ? "#0B0F1A" : "#F5F7FB"
    readonly property color sidebar: dark ? Qt.rgba(0.082, 0.106, 0.169, lite ? 1 : 0.62) : Qt.rgba(1, 1, 1, lite ? 1 : 0.62)
    readonly property color surface: dark ? "#151B2B" : "#FFFFFF"
    readonly property color surfaceRaised: dark ? "#1B2234" : "#EEF1F7"
    readonly property color surfaceHover: dark ? "#222B42" : "#E5E9F2"
    readonly property color line: dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0.04, 0.06, 0.1, 0.09)
    readonly property color lineStrong: dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.04, 0.06, 0.1, 0.16)

    // Text
    readonly property color text: dark ? "#F5F7FB" : "#0B0F1A"
    readonly property color textMuted: dark ? "#9AA3B5" : "#5A6478"
    readonly property color textFaint: dark ? "#667089" : "#8A93A6"

    // Status
    readonly property color good: "#3DD68C"
    readonly property color warning: "#FFB547"
    readonly property color bad: "#FF5D5D"
    readonly property color info: "#5AA9FF"

    function wash(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
    readonly property color accentSoft: wash(accent, dark ? 0.16 : 0.12)
    readonly property color accentLine: wash(accent, 0.45)

    // Type
    readonly property string font: "Inter"
    readonly property string display: "Space Grotesk"
    readonly property int textSmall: 11
    readonly property int textBody: 13
    readonly property int textLarge: 15
    readonly property int titleSmall: 17
    readonly property int title: 22
    readonly property int hero: 30

    // Shape and space
    readonly property int radius: 14
    readonly property int radiusSmall: 10
    readonly property int radiusTiny: 6
    readonly property int gap: 8
    readonly property int pad: 20

    // Motion (none in lite mode)
    readonly property int fast: lite ? 0 : 120
    readonly property int normal: lite ? 0 : 200
    readonly property int slow: lite ? 0 : 320
}
