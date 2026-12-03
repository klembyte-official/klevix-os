// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A soft round glow that fades to nothing at its edge.

import QtQuick
import QtQuick.Shapes

Shape {
    id: glow

    property color color: "#FF7A2F"
    property real strength: 0.2

    preferredRendererType: Shape.CurveRenderer
    Accessible.ignored: true

    ShapePath {
        strokeWidth: -1
        strokeColor: "transparent"
        fillGradient: RadialGradient {
            centerX: glow.width / 2
            centerY: glow.height / 2
            focalX: centerX
            focalY: centerY
            centerRadius: Math.min(glow.width, glow.height) / 2
            focalRadius: 0
            GradientStop { position: 0; color: Qt.rgba(glow.color.r, glow.color.g, glow.color.b, glow.strength) }
            GradientStop { position: 0.45; color: Qt.rgba(glow.color.r, glow.color.g, glow.color.b, glow.strength * 0.45) }
            GradientStop { position: 1; color: Qt.rgba(glow.color.r, glow.color.g, glow.color.b, 0) }
        }
        PathRectangle {
            x: 0
            y: 0
            width: glow.width
            height: glow.height
        }
    }
}
