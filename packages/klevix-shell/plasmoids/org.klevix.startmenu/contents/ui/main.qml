// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Klevix Start: a dashboard (pinned apps, system status, calendar, quick
// actions) with search on top. Apps, search and favourites come from Plasma's
// launcher models (the same ones Kickoff uses), so pinned apps, file search,
// the calculator and unit conversion behave like the rest of Plasma.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PC3
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.coreaddons as KCoreAddons
import org.kde.ksysguard.sensors as Sensors
import org.kde.plasma.private.kicker as Kicker
import org.kde.plasma.private.sessions as Sessions

PlasmoidItem {
    id: root

    readonly property color spark: "#FF7A2F"
    readonly property bool searching: searchText.length > 0
    property string searchText: ""
    property bool showAllApps: false
    property int updatesPending: -1

    preferredRepresentation: compactRepresentation
    activationTogglesExpanded: true
    hideOnWindowDeactivate: true
    switchWidth: Kirigami.Units.gridUnit * 10
    switchHeight: Kirigami.Units.gridUnit * 10
    toolTipMainText: "Start"
    toolTipSubText: "Apps, search and your system"

    onExpandedChanged: () => {
        if (root.expanded) {
            rootModel.refresh()
            searchText = ""
            showAllApps = false
            exec.run("cat /var/lib/klevix/updates-pending 2>/dev/null || echo -1")
        }
    }

    // --- Models ----------------------------------------------------------------------

    Kicker.RootModel {
        id: rootModel
        autoPopulate: false
        appletInterface: root
        flat: true
        sorted: true
        showSeparators: false
        showTopLevelItems: false
        showAllApps: true
        showAllAppsCategorized: false
        showRecentApps: false
        showRecentDocs: false
        showPowerSession: false
        showFavoritesPlaceholder: false

        Component.onCompleted: {
            favoritesModel.initForClient("org.klevix.startmenu.favorites.instance-" + Plasmoid.id)
            if (!Plasmoid.configuration.favoritesPortedToKAstats) {
                if (favoritesModel.count < 1)
                    favoritesModel.portOldFavorites(Plasmoid.configuration.favorites)
                Plasmoid.configuration.favoritesPortedToKAstats = true
            }
        }

        // The "All applications" list is the largest list the root model has.
        function allAppsModel() {
            let best = null
            for (let i = 0; i < count; i++) {
                const m = modelForRow(i)
                if (m && (!best || m.count > best.count))
                    best = m
            }
            return best
        }
    }

    Kicker.RunnerModel {
        id: runnerModel
        appletInterface: root
        mergeResults: true
        favoritesModel: rootModel.favoritesModel
        query: root.searchText
    }

    Sessions.SessionManagement { id: session }
    KCoreAddons.KUser { id: user }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        function run(command) { connectSource(command) }
        onNewData: (source, data) => {
            if (source.startsWith("cat /var/lib/klevix/updates-pending")) {
                const n = parseInt(data.stdout)
                root.updatesPending = isNaN(n) ? -1 : n
            }
            disconnectSource(source)
        }
    }

    // --- Taskbar button --------------------------------------------------------------------

    compactRepresentation: MouseArea {
        id: button
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded
        Accessible.name: "Start"
        Accessible.role: Accessible.Button
        Accessible.description: "Open the start menu"

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height)
            height: width
            radius: Kirigami.Units.cornerRadius * 2
            color: Kirigami.Theme.textColor
            opacity: button.containsMouse || root.expanded ? 0.12 : 0
            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
        }
        Image {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height) * 0.62
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: Kirigami.Theme.backgroundColor.hslLightness < 0.5
                    ? "file:///usr/share/klevix/branding/klevix-mark.svg"
                    : "file:///usr/share/klevix/branding/klevix-mark-ember.svg"
            scale: button.pressed ? 0.9 : 1
            Behavior on scale { NumberAnimation { duration: Kirigami.Units.shortDuration } }
        }
    }

    // --- The menu ----------------------------------------------------------------------

    fullRepresentation: FocusScope {
        id: menu
        Layout.preferredWidth: Plasmoid.configuration.fullscreen ? Screen.width * 0.8 : Kirigami.Units.gridUnit * 38
        Layout.preferredHeight: Plasmoid.configuration.fullscreen ? Screen.height * 0.8 : Kirigami.Units.gridUnit * 40
        Layout.minimumWidth: Kirigami.Units.gridUnit * 30
        Layout.minimumHeight: Kirigami.Units.gridUnit * 32
        focus: true

        // Typing anywhere starts a search.
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (root.searching) root.searchText = ""
                else if (root.showAllApps) root.showAllApps = false
                else root.expanded = false
                event.accepted = true
            } else if (event.text.length === 1 && event.text >= " " && !search.activeFocus) {
                search.forceActiveFocus()
                search.text += event.text
                event.accepted = true
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing * 1.5
            spacing: Kirigami.Units.largeSpacing

            Kirigami.SearchField {
                id: search
                Layout.fillWidth: true
                placeholderText: "Search apps, files, settings, or calculate"
                focus: true
                onTextChanged: root.searchText = text
                Connections { target: root; function onSearchTextChanged() { if (search.text !== root.searchText) search.text = root.searchText } }
                Keys.onDownPressed: results.forceActiveFocus()
                Keys.onReturnPressed: results.triggerCurrent()
                Keys.onEnterPressed: results.triggerCurrent()
                Accessible.name: "Search"
            }

            // Search results ------------------------------------------------------------
            ListView {
                id: results
                visible: root.searching
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: root.searching && runnerModel.count > 0 ? runnerModel.modelForRow(0) : null
                currentIndex: 0
                highlightMoveDuration: 0
                keyNavigationWraps: false
                function triggerCurrent() {
                    if (model && count > 0) {
                        model.trigger(Math.max(0, currentIndex), "", null)
                        root.expanded = false
                    }
                }
                Keys.onReturnPressed: triggerCurrent()
                Keys.onEnterPressed: triggerCurrent()
                Keys.onUpPressed: { if (currentIndex === 0) search.forceActiveFocus(); else decrementCurrentIndex() }
                highlight: Rectangle { radius: Kirigami.Units.cornerRadius * 2; color: root.spark; opacity: 0.22 }
                delegate: PC3.ItemDelegate {
                    width: ListView.view.width
                    highlighted: ListView.isCurrentItem
                    Accessible.name: model.display
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Kirigami.Icon { source: model.decoration; Layout.preferredWidth: Kirigami.Units.iconSizes.medium; Layout.preferredHeight: Layout.preferredWidth }
                        ColumnLayout {
                            spacing: 0
                            Layout.fillWidth: true
                            PC3.Label { text: model.display; elide: Text.ElideRight; Layout.fillWidth: true; font.weight: Font.DemiBold }
                            PC3.Label { text: model.description || ""; visible: text.length > 0; opacity: 0.7; elide: Text.ElideRight; Layout.fillWidth: true; font: Kirigami.Theme.smallFont }
                        }
                    }
                    onClicked: { results.currentIndex = index; results.triggerCurrent() }
                }
                PC3.Label {
                    anchors.centerIn: parent
                    visible: root.searching && results.count === 0
                    text: "No results for “" + root.searchText + "”"
                    opacity: 0.7
                }
            }

            // Dashboard --------------------------------------------------------------------
            ColumnLayout {
                visible: !root.searching
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Kirigami.Units.largeSpacing

                RowLayout {
                    Layout.fillWidth: true
                    Kirigami.Heading { text: root.showAllApps ? "All apps" : "Pinned"; level: 4; Layout.fillWidth: true }
                    PC3.Button {
                        text: root.showAllApps ? "Back" : "All apps"
                        icon.name: root.showAllApps ? "go-previous" : "go-next"
                        onClicked: root.showAllApps = !root.showAllApps
                    }
                }

                // Pinned apps: drag one onto another place to reorder.
                GridView {
                    id: pinned
                    visible: !root.showAllApps
                    Layout.fillWidth: true
                    Layout.preferredHeight: cellHeight * Math.min(3, Math.ceil(count / columns))
                    readonly property int columns: Math.max(1, Math.floor(width / cellWidth))
                    cellWidth: Kirigami.Units.gridUnit * 5.4
                    cellHeight: Kirigami.Units.gridUnit * 5
                    clip: true
                    interactive: count > columns * 3
                    model: rootModel.favoritesModel
                    keyNavigationEnabled: true
                    highlight: Rectangle { radius: Kirigami.Units.cornerRadius * 2; color: root.spark; opacity: 0.2 }
                    highlightMoveDuration: 0
                    Keys.onReturnPressed: if (currentIndex >= 0) { model.trigger(currentIndex, "", null); root.expanded = false }
                    delegate: Item {
                        id: tile
                        width: pinned.cellWidth
                        height: pinned.cellHeight
                        Accessible.name: model.display
                        Accessible.role: Accessible.Button

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: parent.width - Kirigami.Units.smallSpacing * 2
                            spacing: Kirigami.Units.smallSpacing
                            Kirigami.Icon {
                                source: model.decoration
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                                Layout.preferredHeight: Layout.preferredWidth
                            }
                            PC3.Label {
                                text: model.display
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                font: Kirigami.Theme.smallFont
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            onEntered: pinned.currentIndex = index
                            onClicked: { pinned.model.trigger(index, "", null); root.expanded = false }
                            drag.target: dragProxy
                            onPressed: {
                                // Start the drag from this tile, not from where the last one ended.
                                dragProxy.from = -1
                                const start = parent.mapToItem(dragProxy.parent, 0, 0)
                                dragProxy.x = start.x
                                dragProxy.y = start.y
                                dragProxy.from = index
                            }
                            onReleased: {
                                if (dragProxy.Drag.active) {
                                    const centre = dragProxy.mapToItem(pinned.contentItem, dragProxy.width / 2, dragProxy.height / 2)
                                    const to = pinned.indexAt(centre.x, centre.y)
                                    if (to >= 0 && to !== dragProxy.from)
                                        pinned.model.moveRow(dragProxy.from, to)
                                }
                                dragProxy.Drag.active = false
                            }
                        }
                    }
                    Item {
                        id: dragProxy
                        property int from: -1
                        width: pinned.cellWidth
                        height: pinned.cellHeight
                        Drag.active: false
                        onXChanged: if (!Drag.active && from >= 0) Drag.active = true
                    }
                }

                // All apps, alphabetical.
                ListView {
                    id: allApps
                    visible: root.showAllApps
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: root.showAllApps ? rootModel.allAppsModel() : null
                    highlight: Rectangle { radius: Kirigami.Units.cornerRadius * 2; color: root.spark; opacity: 0.2 }
                    highlightMoveDuration: 0
                    keyNavigationEnabled: true
                    Keys.onReturnPressed: if (currentIndex >= 0) { model.trigger(currentIndex, "", null); root.expanded = false }
                    QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
                    delegate: PC3.ItemDelegate {
                        width: ListView.view.width
                        Accessible.name: model.display
                        contentItem: RowLayout {
                            spacing: Kirigami.Units.largeSpacing
                            Kirigami.Icon { source: model.decoration; Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium; Layout.preferredHeight: Layout.preferredWidth }
                            PC3.Label { text: model.display; Layout.fillWidth: true; elide: Text.ElideRight }
                        }
                        onClicked: { allApps.model.trigger(index, "", null); root.expanded = false }
                    }
                }

                // Status, calendar and quick actions.
                GridLayout {
                    visible: !root.showAllApps
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    columns: 2
                    columnSpacing: Kirigami.Units.largeSpacing
                    rowSpacing: Kirigami.Units.largeSpacing

                    Card {
                        title: "This computer"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing
                            Meter { label: "Processor"; sensor: "cpu/all/usage" }
                            Meter { label: "Memory"; sensor: "memory/physical/usedPercent" }
                            Meter { label: "Disk"; sensor: "disk/all/usedPercent" }
                            PC3.Label {
                                Layout.topMargin: Kirigami.Units.smallSpacing
                                text: root.updatesPending > 0 ? root.updatesPending + " updates ready"
                                      : root.updatesPending === 0 ? "Up to date" : "Update check pending"
                                color: root.updatesPending > 0 ? root.spark : Kirigami.Theme.textColor
                                font: Kirigami.Theme.smallFont
                                Accessible.role: Accessible.Button
                                Accessible.name: text + ", open updates in Klevix Center"
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.expanded = false; exec.run("setsid -f klevix-center --page updates") }
                                }
                            }
                            PC3.ToolButton {
                                text: "Task manager"
                                icon.name: "speedometer"
                                display: PC3.AbstractButton.TextBesideIcon
                                font: Kirigami.Theme.smallFont
                                onClicked: { root.expanded = false; exec.run("setsid -f klevix-center --page performance") }
                            }
                        }
                    }

                    Card {
                        title: Qt.formatDate(new Date(), "MMMM yyyy")
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        ColumnLayout {
                            spacing: 0
                            QQC2.DayOfWeekRow {
                                locale: Qt.locale()
                                Layout.fillWidth: true
                                delegate: PC3.Label { text: shortName; horizontalAlignment: Text.AlignHCenter; opacity: 0.6; font: Kirigami.Theme.smallFont }
                            }
                            QQC2.MonthGrid {
                                Layout.fillWidth: true
                                month: new Date().getMonth()
                                year: new Date().getFullYear()
                                locale: Qt.locale()
                                delegate: PC3.Label {
                                    required property var model
                                    readonly property bool today: model.today
                                    text: model.day
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    opacity: model.month === new Date().getMonth() ? 1 : 0.35
                                    font.weight: today ? Font.Bold : Font.Normal
                                    color: today ? "#0B0F1A" : Kirigami.Theme.textColor
                                    background: Rectangle { visible: today; radius: height / 2; color: root.spark }
                                }
                            }
                            Weather { Layout.fillWidth: true; Layout.topMargin: Kirigami.Units.smallSpacing }
                        }
                    }

                    RowLayout {
                        Layout.columnSpan: 2
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing
                        QuickAction { text: "Screenshot"; iconName: "spectacle"; onTriggered: { root.expanded = false; exec.run("setsid -f spectacle -r") } }
                        QuickAction { text: "Game mode"; iconName: "input-gaming"; onTriggered: exec.run("klevix profile gaming") }
                        QuickAction { text: "Lock"; iconName: "system-lock-screen"; onTriggered: { root.expanded = false; session.lock() } }
                        QuickAction { text: "Settings"; iconName: "preferences-system"; onTriggered: { root.expanded = false; exec.run("setsid -f klevix-settings") } }
                    }
                }
                Item { Layout.fillHeight: true }
            }

            // Footer: profile on the left, power on the right --------------------------------
            Kirigami.Separator { Layout.fillWidth: true }
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                // Profile picture in a circle; the account icon when there is none.
                Rectangle {
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Layout.preferredWidth
                    radius: width / 2
                    color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.1)
                    clip: true
                    Image {
                        id: face
                        anchors.fill: parent
                        source: user.faceIconUrl
                        sourceSize: Qt.size(width * 2, height * 2)
                        fillMode: Image.PreserveAspectCrop
                        visible: status === Image.Ready
                    }
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: parent.width * 0.7
                        height: width
                        source: "user-identity"
                        visible: face.status !== Image.Ready
                    }
                }
                PC3.Label {
                    text: user.fullName || user.loginName
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    font.weight: Font.DemiBold
                }
                PowerButton { iconName: "system-lock-screen"; text: "Lock"; onClicked: { root.expanded = false; session.lock() } }
                PowerButton { iconName: "system-log-out"; text: "Sign out"; onClicked: session.requestLogout(Sessions.SessionManagement.Skip) }
                PowerButton { iconName: "system-reboot"; text: "Restart"; onClicked: session.requestReboot(Sessions.SessionManagement.Skip) }
                PowerButton { iconName: "system-shutdown"; text: "Shut down"; onClicked: session.requestShutdown(Sessions.SessionManagement.Skip) }
            }
        }
    }

    // --- Pieces ---------------------------------------------------------------------------

    component Card: Rectangle {
        id: card
        default property alias content: body.data
        property string title: ""
        radius: Kirigami.Units.cornerRadius * 3
        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05)
        implicitHeight: body.implicitHeight + Kirigami.Units.largeSpacing * 2
        // Content from the top; the card itself may be taller than it.
        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing
            PC3.Label { text: card.title; font.weight: Font.DemiBold; opacity: 0.85 }
        }
    }

    component Meter: ColumnLayout {
        id: meter
        property string label: ""
        property string sensor: ""
        Layout.fillWidth: true
        spacing: 2
        Sensors.Sensor { id: s; sensorId: meter.sensor; updateRateLimit: 2000 }
        RowLayout {
            Layout.fillWidth: true
            PC3.Label { text: meter.label; Layout.fillWidth: true; font: Kirigami.Theme.smallFont }
            PC3.Label { text: isNaN(s.value) ? "" : Math.round(s.value) + "%"; font: Kirigami.Theme.smallFont; opacity: 0.8 }
        }
        Rectangle {
            Layout.fillWidth: true
            height: 6
            radius: 3
            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, (isNaN(s.value) ? 0 : s.value) / 100))
                height: parent.height
                radius: 3
                color: root.spark
            }
        }
    }

    component QuickAction: PC3.ToolButton {
        property string iconName: ""
        signal triggered()
        Layout.fillWidth: true
        display: PC3.AbstractButton.TextUnderIcon
        icon.name: iconName
        onClicked: triggered()
        Accessible.name: text
    }

    component PowerButton: PC3.ToolButton {
        property string iconName: ""
        icon.name: iconName
        display: PC3.AbstractButton.IconOnly
        PC3.ToolTip.text: text
        PC3.ToolTip.visible: hovered
        PC3.ToolTip.delay: Kirigami.Units.toolTipDelay
        Accessible.name: text
    }

    // Weather from Open-Meteo (no account). Off until the user turns it on.
    component Weather: ColumnLayout {
        id: weather
        property string summary: ""
        property bool asking: false
        spacing: Kirigami.Units.smallSpacing

        function codeText(code) {
            if (code === 0) return "Clear"
            if (code <= 3) return "Partly cloudy"
            if (code <= 48) return "Fog"
            if (code <= 67) return "Rain"
            if (code <= 77) return "Snow"
            if (code <= 82) return "Showers"
            return "Thunderstorm"
        }
        function refresh() {
            if (!Plasmoid.configuration.showWeather) return
            const xhr = new XMLHttpRequest()
            xhr.onreadystatechange = function () {
                if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200) return
                const current = JSON.parse(xhr.responseText).current
                weather.summary = Plasmoid.configuration.weatherCity + ": " + Math.round(current.temperature_2m) + "°, " + weather.codeText(current.weather_code)
            }
            xhr.open("GET", "https://api.open-meteo.com/v1/forecast?latitude=" + Plasmoid.configuration.weatherLatitude
                     + "&longitude=" + Plasmoid.configuration.weatherLongitude + "&current=temperature_2m,weather_code")
            xhr.send()
        }
        function lookUp(city) {
            const xhr = new XMLHttpRequest()
            xhr.onreadystatechange = function () {
                if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200) return
                const hits = JSON.parse(xhr.responseText).results
                if (!hits || hits.length === 0) { weather.summary = "City not found"; return }
                Plasmoid.configuration.weatherCity = hits[0].name
                Plasmoid.configuration.weatherLatitude = hits[0].latitude
                Plasmoid.configuration.weatherLongitude = hits[0].longitude
                Plasmoid.configuration.showWeather = true
                weather.asking = false
                weather.refresh()
            }
            xhr.open("GET", "https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(city))
            xhr.send()
        }
        Component.onCompleted: refresh()
        Connections { target: root; function onExpandedChanged() { if (root.expanded) weather.refresh() } }

        PC3.Label { visible: Plasmoid.configuration.showWeather; text: weather.summary; font: Kirigami.Theme.smallFont }
        PC3.Button {
            visible: !Plasmoid.configuration.showWeather && !weather.asking
            text: "Show weather"
            icon.name: "weather-clear"
            flat: true
            onClicked: weather.asking = true
        }
        PC3.TextField {
            visible: weather.asking
            Layout.fillWidth: true
            placeholderText: "Your city"
            onAccepted: weather.lookUp(text)
        }
    }
}
