// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A QR code on a white tile. Loaded with a Loader: when org.kde.prison is
// missing the Loader fails quietly and only the QR code is left out.

import QtQuick
import org.kde.prison as Prison

Rectangle {
    id: tile

    property string content: ""

    implicitWidth: 148
    implicitHeight: 148
    radius: 12
    color: "#FFFFFF"

    Prison.Barcode {
        anchors.fill: parent
        anchors.margins: 10
        barcodeType: Prison.Barcode.QRCode
        content: tile.content
        foregroundColor: "#0B0F1A"
        backgroundColor: "#FFFFFF"
    }
}
