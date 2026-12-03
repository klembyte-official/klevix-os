// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A circular gauge with the value in the middle.

import QtQuick
import QtQuick.Shapes
import org.klevix.ui

Item {
    id: ring

    property real value: 0 // 0..1
    property string text: Math.round(value * 100) + "%"
    property string caption: ""
    property color tone: value > 0.9 ? Theme.bad : value > 0.75 ? Theme.warning : Theme.accent
    property real thickness: 9

    implicitWidth: 120
    implicitHeight: 120
    Accessible.role: Accessible.ProgressBar
    Accessible.name: caption + " " + text

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: Theme.surfaceRaised
            strokeWidth: ring.thickness
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: ring.width / 2 - ring.thickness
                radiusY: radiusX
                startAngle: 135
                sweepAngle: 270
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: ring.tone
            strokeWidth: ring.thickness
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: ring.width / 2 - ring.thickness
                radiusY: radiusX
                startAngle: 135
                sweepAngle: Math.max(0.5, 270 * Math.max(0, Math.min(1, ring.value)))
                Behavior on sweepAngle { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
            }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 0
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: ring.text
            color: Theme.text
            font.family: Theme.display
            font.pixelSize: ring.width * 0.2
            font.weight: Font.DemiBold
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: ring.caption.length > 0
            text: ring.caption
            color: Theme.textMuted
            font.pixelSize: Theme.textSmall
        }
    }
}
