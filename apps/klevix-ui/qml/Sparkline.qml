// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A small line graph with a soft fill: values is a list of numbers, scaled
// between 0 and max (or the largest value when max is 0).

import QtQuick
import QtQuick.Shapes
import org.klevix.ui

Item {
    id: spark

    property var values: []
    property real max: 100
    property int capacity: 60
    property color tone: Theme.accent

    implicitWidth: 240
    implicitHeight: 64

    readonly property real ceiling: {
        if (max > 0) return max
        let m = 1
        for (let i = 0; i < values.length; i++) m = Math.max(m, values[i])
        return m * 1.15
    }
    readonly property var points: {
        const pts = []
        const n = values.length
        if (n < 2) return pts
        const step = width / Math.max(1, capacity - 1)
        const start = width - step * (n - 1)
        for (let i = 0; i < n; i++) {
            const v = Math.max(0, Math.min(ceiling, values[i]))
            pts.push(Qt.point(start + step * i, height - 2 - (height - 4) * v / ceiling))
        }
        return pts
    }

    Shape {
        anchors.fill: parent
        visible: spark.points.length > 1
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; y1: 0; x2: 0; y2: spark.height
                GradientStop { position: 0; color: Theme.wash(spark.tone, 0.28) }
                GradientStop { position: 1; color: Theme.wash(spark.tone, 0) }
            }
            PathPolyline {
                path: spark.points.length > 1
                      ? [Qt.point(spark.points[0].x, spark.height)].concat(spark.points).concat([Qt.point(spark.width, spark.height)])
                      : []
            }
        }
        ShapePath {
            strokeColor: spark.tone
            strokeWidth: 2
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathPolyline { path: spark.points }
        }
    }
}
