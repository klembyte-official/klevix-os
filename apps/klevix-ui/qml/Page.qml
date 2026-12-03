// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// A scrolling page with a title. Children stack in a column (Layout.*
// properties apply), centred with a readable maximum width.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import org.klevix.ui

Flickable {
    id: page

    property string title: ""
    property string subtitle: ""
    property int maxWidth: 1080
    property alias headerActions: header.actions
    default property alias content: column.data

    contentWidth: width
    contentHeight: column.implicitHeight + 72
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick

    ScrollBar.vertical: ScrollBar {
        id: bar
        policy: page.contentHeight > page.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
        contentItem: Rectangle {
            implicitWidth: 6
            radius: 3
            color: Theme.lineStrong
            opacity: bar.active ? 1 : 0.4
        }
    }

    PageHeader {
        id: header
        x: column.x
        y: 32
        width: column.width
        title: page.title
        subtitle: page.subtitle
        visible: page.title.length > 0
    }

    ColumnLayout {
        id: column
        width: Math.min(page.width - 72, page.maxWidth)
        x: (page.width - width) / 2
        y: header.visible ? header.y + header.height + 24 : 32
        spacing: 16
    }
}
