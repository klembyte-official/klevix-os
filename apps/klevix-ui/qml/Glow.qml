// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A soft radial glow (behind hero cards). Hidden in lite mode.

import QtQuick
import QtQuick.Shapes
import org.klevix.ui

Shape {
    id: glow

    property color color: Theme.accent
    property real strength: Theme.dark ? 0.22 : 0.14

    width: 400
    height: 400
    visible: !Theme.lite
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeColor: "transparent"
        fillGradient: RadialGradient {
            centerX: glow.width / 2
            centerY: glow.height / 2
            centerRadius: glow.width / 2
            focalX: centerX
            focalY: centerY
            GradientStop { position: 0; color: Theme.wash(glow.color, glow.strength) }
            GradientStop { position: 0.45; color: Theme.wash(glow.color, glow.strength * 0.45) }
            GradientStop { position: 1; color: Theme.wash(glow.color, 0) }
        }
        PathRectangle { x: 0; y: 0; width: glow.width; height: glow.height }
    }
}
