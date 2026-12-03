// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

import QtQuick
import QtQuick.Shapes
import org.klevix.ui

Item {
    id: spinner

    property int size: 24
    property color color: Theme.accent

    implicitWidth: size
    implicitHeight: size
    Accessible.role: Accessible.Animation
    Accessible.name: "Working"

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: spinner.color
            strokeWidth: Math.max(2, spinner.size / 9)
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: spinner.size / 2
                centerY: spinner.size / 2
                radiusX: spinner.size / 2 - Math.max(2, spinner.size / 9)
                radiusY: radiusX
                startAngle: 0
                sweepAngle: 270
            }
        }
        RotationAnimator on rotation {
            running: spinner.visible
            from: 0
            to: 360
            loops: Animation.Infinite
            duration: 900
        }
    }
}
