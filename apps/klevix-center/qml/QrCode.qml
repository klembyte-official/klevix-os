// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A QR code (KDE Prison). Loaded through a Loader, so a missing module only
// hides the code; the sign-in code and link are shown as text as well.

import QtQuick
import org.kde.prison as Prison

Rectangle {
    property string content: ""
    color: "white"
    radius: 12

    Prison.Barcode {
        anchors.fill: parent
        anchors.margins: 10
        barcodeType: Prison.Barcode.QRCode
        content: parent.content
        foregroundColor: "#0B0F1A"
        backgroundColor: "white"
    }
}
