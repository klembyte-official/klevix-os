// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
// Klevix installer: graphical screens. The engine behind them is shared with
// the text installer (klevix_installer.engine).

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    width: 1280
    height: 800
    title: "Klevix installer"
    color: night
    font.family: "Inter"
    font.pixelSize: 15

    // Brand colours (logo library): Night, Night-raised, Spark Orange, Ember, Mist, muted.
    readonly property color night: "#0B0F1A"
    readonly property color raised: "#151B2B"
    readonly property color raised2: "#1D2538"
    readonly property color line: "#2A3550"
    readonly property color spark: "#FF7A2F"
    readonly property color ember: "#E2581A"
    readonly property color mist: "#F5F7FB"
    readonly property color muted: "#9AA3B5"
    readonly property color danger: "#F2555A"
    readonly property color ok: "#3DD68C"

    readonly property var stepNames: ["Language", "Network", "Disk", "Account", "Options", "Summary", "Install"]
    property int step: startStep
    property string error: ""
    property bool busy: false
    property bool installing: step === 6

    function next() {
        if (busy || installing) return
        error = ""
        const page = pages.itemAt(step)
        const message = page.submit()
        if (message === "async") { busy = true; return }
        if (message) { error = message; return }
        go(step + 1)
    }
    function back() {
        if (busy || installing || step === 0) return
        error = ""
        go(step - 1)
    }
    function go(index) {
        step = index
        const page = pages.itemAt(index)
        if (page.entered) page.entered()
        page.forceActiveFocus()
        focusTimer.restart()
    }
    // Development aid (tools/gui_check.py): render the whole window, popups included.
    function grabTo(path) { contentItem.parent.grabToImage(result => result.saveToFile(path)) }
    // Restarted with another keyboard layout: open the page after Language properly.
    Component.onCompleted: if (startStep > 0 && startStep < 6) Qt.callLater(() => win.go(startStep))
    Timer { id: focusTimer; interval: 50; onTriggered: { const p = pages.itemAt(win.step); if (p.firstField) p.firstField.forceActiveFocus() } }

    Shortcut { sequences: ["Return", "Enter"]; enabled: !eraseDialog.visible && !logPopup.visible; onActivated: win.next() }
    Shortcut { sequence: "Escape"; enabled: !eraseDialog.visible && !logPopup.visible; onActivated: win.back() }
    Shortcut { sequence: "F2"; onActivated: logPopup.visible ? logPopup.close() : logPopup.open() }

    // --- Building blocks ---------------------------------------------------------------

    component Label2: Label { color: win.mist; wrapMode: Text.WordWrap }
    component Hint: Label { color: win.muted; wrapMode: Text.WordWrap; font.pixelSize: 13 }
    component Section: Label { color: win.spark; font.pixelSize: 13; font.weight: Font.DemiBold; font.letterSpacing: 0.6; topPadding: 18 }
    component FieldLabel: Label { color: win.mist; font.pixelSize: 13; topPadding: 12; bottomPadding: 4 }

    component Field: TextField {
        Layout.preferredWidth: 420
        color: win.mist
        placeholderTextColor: "#5B667C"
        selectionColor: win.spark
        selectedTextColor: win.night
        leftPadding: 14; rightPadding: 14; topPadding: 10; bottomPadding: 10
        background: Rectangle {
            radius: 10
            color: win.raised
            border.width: parent.activeFocus ? 2 : 1
            border.color: parent.activeFocus ? win.spark : win.line
        }
    }

    component Choice: ComboBox {
        id: combo
        Layout.preferredWidth: 420
        textRole: "label"
        valueRole: "value"
        font: win.font
        contentItem: Label {
            leftPadding: 14
            text: combo.displayText
            color: win.mist
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        indicator: Label { x: combo.width - width - 14; anchors.verticalCenter: parent.verticalCenter; text: "▾"; color: win.muted }
        background: Rectangle {
            implicitHeight: 42
            radius: 10
            color: win.raised
            border.width: combo.activeFocus ? 2 : 1
            border.color: combo.activeFocus ? win.spark : win.line
        }
        delegate: ItemDelegate {
            width: ListView.view ? ListView.view.width : combo.width
            highlighted: combo.highlightedIndex === index
            leftPadding: 12
            contentItem: Label {
                text: modelData.label
                color: highlighted ? win.night : (combo.currentIndex === index ? win.spark : win.mist)
                font.weight: combo.currentIndex === index ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle { color: highlighted ? win.spark : "transparent"; radius: 6 }
        }
        popup: Popup {
            y: combo.height + 4
            width: combo.width
            padding: 6
            implicitHeight: Math.min(360, list.contentHeight + topPadding + bottomPadding)
            onOpened: list.positionViewAtIndex(combo.currentIndex, ListView.Center)
            contentItem: ListView {
                id: list
                clip: true
                implicitHeight: contentHeight
                model: combo.popup.visible ? combo.delegateModel : null
                currentIndex: combo.highlightedIndex
                highlightMoveDuration: 0
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded }
            }
            background: Rectangle { color: win.raised2; radius: 10; border.color: win.line }
        }

        function openList() { popup.open() }
        function closeList() { popup.close() }

        // Type to search: "amst" finds Europe/Amsterdam, "ned" Nederlands.
        property string typed: ""
        Timer { id: typedReset; interval: 1200; onTriggered: combo.typed = "" }
        function search(text) {
            const needle = text.toLowerCase()
            const items = combo.model
            for (let pass = 0; pass < 2; pass++) {
                for (let i = 0; i < items.length; i++) {
                    const label = items[i].label.toLowerCase()
                    const words = label.split(/[\s\/()_,-]+/)
                    const hit = pass === 0 ? words.some(w => w.startsWith(needle)) : label.includes(needle)
                    if (hit) return i
                }
            }
            return -1
        }
        Keys.onPressed: event => {
            if (event.text.length !== 1 || event.text < " " || event.modifiers & (Qt.ControlModifier | Qt.AltModifier)) return
            typed += event.text
            typedReset.restart()
            const index = search(typed)
            if (index >= 0) {
                if (popup.visible) highlightedIndex = index
                else { currentIndex = index; activated(index) }
            }
            event.accepted = true
        }
    }

    component Toggle: CheckBox {
        id: box
        spacing: 12
        indicator: Rectangle {
            implicitWidth: 22; implicitHeight: 22; radius: 6
            x: box.leftPadding; y: (box.height - height) / 2
            color: box.checked ? win.spark : win.raised
            border.width: box.activeFocus ? 2 : 1
            border.color: box.activeFocus ? win.mist : (box.checked ? win.spark : win.line)
            Label { anchors.centerIn: parent; text: "✓"; visible: box.checked; color: win.night; font.bold: true }
        }
        contentItem: Label {
            leftPadding: box.indicator.width + box.spacing
            text: box.text
            color: box.enabled ? win.mist : win.muted
            verticalAlignment: Text.AlignVCenter
        }
    }

    component Option: RadioButton {
        id: radio
        spacing: 12
        indicator: Rectangle {
            implicitWidth: 22; implicitHeight: 22; radius: 11
            x: radio.leftPadding; y: (radio.height - height) / 2
            color: win.raised
            border.width: radio.activeFocus ? 2 : 1
            border.color: radio.activeFocus ? win.mist : (radio.checked ? win.spark : win.line)
            Rectangle { anchors.centerIn: parent; width: 10; height: 10; radius: 5; color: win.spark; visible: radio.checked }
        }
        contentItem: Label {
            leftPadding: radio.indicator.width + radio.spacing
            text: radio.text
            color: radio.enabled ? win.mist : win.muted
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 8
            color: radio.activeFocus ? win.raised : "transparent"
        }
    }

    component KxButton: Button {
        id: btn
        property bool primary: false
        property bool dangerous: false
        leftPadding: 22; rightPadding: 22; topPadding: 11; bottomPadding: 11
        font.weight: primary || dangerous ? Font.DemiBold : Font.Normal
        contentItem: Label {
            text: btn.text
            color: btn.primary || btn.dangerous ? win.night : (btn.enabled ? win.mist : win.muted)
            horizontalAlignment: Text.AlignHCenter
            font: btn.font
        }
        background: Rectangle {
            radius: 10
            color: btn.dangerous ? win.danger : btn.primary ? (btn.down ? win.ember : win.spark) : win.raised
            opacity: btn.enabled ? 1 : 0.5
            border.width: btn.activeFocus ? 2 : (btn.primary || btn.dangerous ? 0 : 1)
            border.color: btn.activeFocus ? win.mist : win.line
        }
    }

    component Page: Item {
        property string title: ""
        property string intro: ""
        property Item firstField: null
        function submit() { return "" }
        default property alias body: column.data
        Flickable {
            anchors.fill: parent
            contentHeight: column.implicitHeight + 40
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            ColumnLayout {
                id: column
                width: Math.min(parent.width, 720)
                spacing: 2
                Label { text: title; color: win.mist; font.family: "Space Grotesk"; font.pixelSize: 30; font.weight: Font.DemiBold; bottomPadding: 4 }
                Hint { text: intro; visible: intro.length > 0; Layout.fillWidth: true; font.pixelSize: 15; bottomPadding: 6 }
            }
        }
    }

    // --- Layout ------------------------------------------------------------------------

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 280
            color: win.raised
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 36
                spacing: 6
                Image {
                    source: logoUrl
                    sourceSize.width: 180
                    Layout.preferredWidth: 180
                    fillMode: Image.PreserveAspectFit
                    Layout.bottomMargin: 36
                }
                Repeater {
                    model: win.stepNames
                    delegate: RowLayout {
                        spacing: 12
                        Layout.fillWidth: true
                        Rectangle {
                            width: 26; height: 26; radius: 13
                            color: index < win.step ? win.spark : "transparent"
                            border.width: 2
                            border.color: index <= win.step ? win.spark : win.line
                            Label {
                                anchors.centerIn: parent
                                text: index < win.step ? "✓" : (index + 1)
                                color: index < win.step ? win.night : (index === win.step ? win.spark : win.muted)
                                font.pixelSize: 12; font.bold: true
                            }
                        }
                        Label {
                            text: modelData
                            color: index === win.step ? win.mist : win.muted
                            font.weight: index === win.step ? Font.DemiBold : Font.Normal
                            Layout.topMargin: 8; Layout.bottomMargin: 8
                        }
                    }
                }
                Item { Layout.fillHeight: true }
                Hint { text: "F2  install log\nCtrl+Alt+F2  text console"; font.pixelSize: 12; color: "#5B667C" }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            StackLayout {
                id: pages
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 48
                Layout.bottomMargin: 8
                currentIndex: win.step

                // 1. Language and keyboard -------------------------------------------------
                Page {
                    id: langPage
                    title: "Language and keyboard"
                    intro: "Choose the language of your Klevix system and the layout of your keyboard."
                    firstField: language
                    property bool tzTouched: false
                    function submit() { return installer.setLanguage(language.currentValue, keyboard.currentValue, timezone.currentValue) }
                    FieldLabel { text: "Language" }
                    Choice {
                        id: language
                        objectName: "language"
                        model: installer.languages
                        Component.onCompleted: currentIndex = Math.max(0, indexOfValue(installer.preset.locale))
                        onActivated: if (!langPage.tzTouched) timezone.currentIndex = timezone.indexOfValue(installer.defaultTimezone(currentValue))
                    }
                    FieldLabel { text: "Keyboard layout" }
                    Choice {
                        id: keyboard
                        objectName: "keyboard"
                        model: installer.keyboards
                        Component.onCompleted: currentIndex = Math.max(0, indexOfValue(installer.preset.keyboard))
                    }
                    Field { placeholderText: "Type here to test your keyboard" }
                    FieldLabel { text: "Time zone" }
                    Choice {
                        id: timezone
                        objectName: "timezone"
                        model: installer.timezones
                        Component.onCompleted: currentIndex = Math.max(0, indexOfValue(installer.preset.timezone !== "Etc/UTC" ? installer.preset.timezone : installer.defaultTimezone(installer.preset.locale)))
                        onActivated: langPage.tzTouched = true
                    }
                }

                // 2. Network ----------------------------------------------------------------
                Page {
                    id: netPage
                    title: "Network"
                    intro: "Klevix installs without a network too. With one, the installer adds your browser, apps and drivers, and can import SSH keys from GitHub."
                    firstField: dhcp
                    property string mode: "dhcp"
                    function entered() { status.text = installer.addressesText(); if (installer.hasWifi) installer.scanWifi() }
                    function submit() {
                        const message = installer.setNetwork(mode, iface.currentText, address.text, gateway.text, dns.text,
                                                             ssid.currentIndex > 0 ? ssid.currentValue : "", wifiPass.text)
                        if (message) return message
                        status.text = "Connecting..."
                        return "async"
                    }
                    Connections {
                        target: installer
                        function onNetworkApplied(online, text) {
                            status.text = text
                            win.busy = false
                            if (netPage.mode !== "offline" && !online)
                                win.error = "No internet connection. You can go on: the install then works offline."
                            win.go(2)
                        }
                        function onWifiScanned(networks) {
                            const items = [{ value: "", label: networks.length ? "Choose a network" : "No wifi networks found" }]
                            for (const n of networks) items.push({ value: n.ssid, label: n.ssid + "  (" + n.signal + "%" + (n.open ? ", open" : "") + ")" })
                            ssid.model = items
                        }
                    }
                    Label { id: status; color: text.startsWith("Connected") ? win.ok : win.muted; topPadding: 6 }
                    Section { text: "CONNECTION" }
                    ButtonGroup { id: modeGroup }
                    Option { id: dhcp; text: "Automatic (DHCP)"; checked: true; ButtonGroup.group: modeGroup; onToggled: if (checked) netPage.mode = "dhcp" }
                    Option { text: "Manual (static IP address)"; ButtonGroup.group: modeGroup; onToggled: if (checked) netPage.mode = "static" }
                    Option { text: "No network: install offline"; ButtonGroup.group: modeGroup; onToggled: if (checked) netPage.mode = "offline" }
                    ColumnLayout {
                        visible: netPage.mode === "static"
                        spacing: 2
                        FieldLabel { text: "Network interface" }
                        Choice { id: iface; model: installer.interfaces.map(i => ({ value: i, label: i })) }
                        FieldLabel { text: "Address with prefix" }
                        Field { id: address; placeholderText: "for example 192.168.1.50/24" }
                        FieldLabel { text: "Gateway" }
                        Field { id: gateway; placeholderText: "for example 192.168.1.1" }
                        FieldLabel { text: "DNS servers, separated by spaces" }
                        Field { id: dns; text: "1.1.1.1 9.9.9.9" }
                    }
                    ColumnLayout {
                        visible: installer.hasWifi && netPage.mode !== "offline"
                        spacing: 2
                        Section { text: "WIFI (OPTIONAL)" }
                        Choice { id: ssid; model: [{ value: "", label: "Searching for networks..." }] }
                        Field { id: wifiPass; placeholderText: "Wifi password"; echoMode: TextInput.Password }
                    }
                }

                // 3. Disk -------------------------------------------------------------------
                Page {
                    id: diskPage
                    title: "Disk"
                    intro: "Klevix uses a whole disk. Everything on the disk you choose is erased."
                    firstField: diskList
                    property string chosen: ""
                    function submit() {
                        const message = installer.setDisk(chosen, encrypt.checked, pass1.text, pass2.text)
                        if (message) return message
                        eraseDialog.open()
                        return "async"
                    }
                    Component.onCompleted: {
                        for (const d of installer.disks) if (d.eligible) { chosen = d.path; break }
                    }
                    FieldLabel { text: "Install to" }
                    ListView {
                        id: diskList
                        Layout.preferredWidth: 560
                        Layout.preferredHeight: contentHeight
                        interactive: false
                        spacing: 8
                        model: installer.disks
                        keyNavigationEnabled: true
                        currentIndex: Math.max(0, installer.disks.findIndex(d => d.path === diskPage.chosen))
                        onCurrentIndexChanged: if (model[currentIndex] && model[currentIndex].eligible) diskPage.chosen = model[currentIndex].path
                        delegate: Rectangle {
                            width: 560; height: 64; radius: 12
                            readonly property bool selected: diskPage.chosen === modelData.path
                            color: selected ? win.raised2 : win.raised
                            border.width: selected ? 2 : 1
                            border.color: selected ? (diskList.activeFocus ? win.mist : win.spark) : win.line
                            opacity: modelData.eligible ? 1 : 0.45
                            ColumnLayout {
                                anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 18
                                spacing: 2
                                Label { text: modelData.path + "   " + modelData.label; color: win.mist; font.weight: Font.DemiBold; Layout.topMargin: 12 }
                                Label {
                                    text: modelData.eligible ? (modelData.windows ? "Windows found on this disk: it will be erased" : "Ready to use") : modelData.reason
                                    color: modelData.windows ? win.spark : win.muted; font.pixelSize: 13
                                }
                            }
                            MouseArea { anchors.fill: parent; enabled: modelData.eligible; onClicked: { diskPage.chosen = modelData.path; diskList.forceActiveFocus() } }
                        }
                    }
                    RowLayout {
                        spacing: 10; Layout.topMargin: 12
                        KxButton { text: "Install next to Windows (beta)"; enabled: false }
                        KxButton { text: "Advanced (beta)"; enabled: false }
                    }
                    Section { text: "ENCRYPTION" }
                    Toggle { id: encrypt; text: "Encrypt the disk (recommended)"; checked: true }
                    ColumnLayout {
                        visible: encrypt.checked
                        spacing: 6
                        Hint { text: "You type this passphrase every time Klevix starts. If you lose it, your files are lost."; Layout.preferredWidth: 520 }
                        Field { id: pass1; placeholderText: "Passphrase, at least 8 characters"; echoMode: TextInput.Password }
                        Field { id: pass2; placeholderText: "Repeat the passphrase"; echoMode: TextInput.Password }
                    }
                }

                // 4. Account ----------------------------------------------------------------
                Page {
                    title: "Your account"
                    intro: "This account can install software and change the system."
                    firstField: fullName
                    property bool userTouched: installer.preset.username.length > 0
                    function submit() { return installer.setAccount(fullName.text, userName.text, pw1.text, pw2.text, hostName.text, sshKey.text, github.text) }
                    FieldLabel { text: "Your name" }
                    Field { id: fullName; text: installer.preset.fullName; placeholderText: "for example Alex Jansen"
                            onTextEdited: if (!parent.parent.parent.parent.userTouched) userName.text = installer.suggestUsername(text) }
                    FieldLabel { text: "User name" }
                    Field { id: userName; text: installer.preset.username; placeholderText: "for example alex"; onTextEdited: parent.parent.parent.parent.userTouched = true }
                    FieldLabel { text: "Password" }
                    Field { id: pw1; echoMode: TextInput.Password; placeholderText: "At least 6 characters" }
                    Field { id: pw2; echoMode: TextInput.Password; placeholderText: "Repeat the password" }
                    FieldLabel { text: "Computer name" }
                    Field { id: hostName; text: installer.suggestedHostname }
                    Section { text: "REMOTE ACCESS (SSH)" }
                    Hint { text: "SSH is on, accepts keys only (no passwords), and only from your local network."; Layout.preferredWidth: 520 }
                    Field { id: sshKey; placeholderText: "Optional: paste a public key (ssh-ed25519 AAAA...)" }
                    Field { id: github; placeholderText: "Optional: import keys from a GitHub user name" }
                }

                // 5. Options ----------------------------------------------------------------
                Page {
                    title: "Options"
                    firstField: lite
                    function submit() {
                        installer.setOptions(lite.checked, backports.checked, nvidiaBox.checked,
                                             browserGroup.checkedButton ? browserGroup.checkedButton.value : "none",
                                             bundleGroup.checkedButton ? bundleGroup.checkedButton.value : "minimal")
                        return ""
                    }
                    Section { text: "PERFORMANCE" }
                    Toggle { id: lite; text: "Lite mode: no blur or animations"; checked: installer.preset.lite }
                    Hint { text: installer.lowMemory ? "Recommended for this computer: it has 4 GB of memory or less." : "For older computers with 4 GB of memory or a hard disk." }
                    Section { text: "HARDWARE" }
                    Toggle { id: backports; text: "Newer kernel from Debian backports"; enabled: installer.online }
                    Hint { text: "For very new graphics cards and processors." + (installer.online ? "" : " Needs a network.") }
                    Toggle { id: nvidiaBox; visible: installer.nvidia; enabled: installer.online; checked: installer.nvidia && installer.online
                             text: "Install the NVIDIA driver (NVIDIA graphics card found)" }
                    Section { text: "WEB BROWSER" }
                    ButtonGroup { id: browserGroup }
                    Repeater {
                        model: installer.browsers
                        Option { required property var modelData; property string value: modelData.value
                                 text: modelData.label; enabled: installer.online || value === "none"
                                 checked: installer.online ? value === "firefox" : value === "none"; ButtonGroup.group: browserGroup }
                    }
                    Section { text: "APPS" }
                    ButtonGroup { id: bundleGroup }
                    Repeater {
                        model: installer.bundles
                        Option { required property var modelData; property string value: modelData.value
                                 text: modelData.label; enabled: installer.online || value === "minimal"
                                 checked: value === "minimal"; ButtonGroup.group: bundleGroup }
                    }
                    Hint { visible: !installer.online; text: "Without a network, browsers and apps can be added after the install." }
                }

                // 6. Summary ----------------------------------------------------------------
                Page {
                    id: summaryPage
                    title: "Ready to install"
                    intro: "Check your choices. The disk is only changed when you choose Install Klevix."
                    property var rows: []
                    function entered() { rows = installer.summary() }
                    GridLayout {
                        columns: 2; columnSpacing: 28; rowSpacing: 12; Layout.topMargin: 12
                        Repeater {
                            model: summaryPage.rows.length * 2
                            Label {
                                readonly property var row: summaryPage.rows[Math.floor(index / 2)]
                                text: row ? row[index % 2] : ""
                                color: index % 2 === 0 ? win.muted : (row && row[0] === "Disk" ? win.spark : win.mist)
                                Layout.maximumWidth: 520; wrapMode: Text.WordWrap
                            }
                        }
                    }
                }

                // 7. Install ----------------------------------------------------------------
                Page {
                    id: installPage
                    title: done ? "Klevix is installed" : (failed ? "The install failed" : "Installing Klevix")
                    property bool done: false
                    property bool failed: false
                    property real fraction: 0
                    property string stage: "Preparing"
                    property var notes: []
                    function entered() { installer.startInstall() }
                    Connections {
                        target: installer
                        function onProgressChanged(f, t) { installPage.fraction = f; installPage.stage = t }
                        function onInstallFinished(n) { installPage.notes = n; installPage.done = true; restartButton.forceActiveFocus() }
                        function onInstallFailed(m) { installPage.failed = true; win.error = m }
                    }
                    Label { text: installPage.done ? "Remove the installation medium, then restart." : installPage.stage; color: installPage.done ? win.ok : win.mist; topPadding: 8 }
                    ProgressBar {
                        id: bar
                        Layout.preferredWidth: 620; Layout.topMargin: 14
                        value: installPage.fraction
                        background: Rectangle { implicitHeight: 10; radius: 5; color: win.raised }
                        contentItem: Item {
                            Rectangle { width: bar.visualPosition * parent.width; height: parent.height; radius: 5; color: installPage.done ? win.ok : win.spark }
                        }
                    }
                    Label { text: Math.round(installPage.fraction * 100) + "%"; color: win.muted; topPadding: 6 }
                    Repeater { model: installPage.notes; Hint { text: "• " + modelData; Layout.preferredWidth: 620; topPadding: 6 } }
                    KxButton {
                        id: restartButton
                        visible: installPage.done || installPage.failed
                        primary: true; text: "Restart now"; Layout.topMargin: 24
                        onClicked: installer.restart()
                    }
                }
            }

            // Bottom bar: messages and the main buttons.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 84
                color: win.night
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 48; anchors.rightMargin: 48
                    spacing: 12
                    Label { text: win.error; color: win.danger; wrapMode: Text.WordWrap; Layout.fillWidth: true; font.pixelSize: 14 }
                    KxButton { text: "Back"; visible: win.step > 0 && !win.installing; enabled: !win.busy; onClicked: win.back() }
                    KxButton {
                        visible: !win.installing
                        primary: true
                        enabled: !win.busy
                        text: win.busy ? "Please wait..." : (win.step === 5 ? "Install Klevix" : "Continue")
                        onClicked: win.next()
                    }
                }
            }
        }
    }

    // --- Dialogs ---------------------------------------------------------------------------

    Popup {
        id: eraseDialog
        anchors.centerIn: parent
        width: 560
        modal: true
        padding: 28
        closePolicy: Popup.CloseOnEscape
        onClosed: win.busy = false
        onOpened: keepButton.forceActiveFocus()
        background: Rectangle { radius: 16; color: win.raised; border.color: win.danger; border.width: 2 }
        Overlay.modal: Rectangle { color: "#B3000000" }
        ColumnLayout {
            anchors.fill: parent
            spacing: 12
            Label { text: "This erases the whole disk"; color: win.mist; font.pixelSize: 22; font.weight: Font.DemiBold }
            Label2 {
                Layout.fillWidth: true
                text: "Everything on " + diskPage.chosen + " is deleted. This cannot be undone.\n\nThe disk is only changed when you start the install on the last page."
            }
            RowLayout {
                Layout.topMargin: 12; spacing: 12
                KxButton { id: keepButton; text: "Back"; onClicked: eraseDialog.close() }
                KxButton { text: "Use this disk"; dangerous: true; onClicked: { eraseDialog.close(); win.go(3) } }
            }
        }
    }

    Popup {
        id: logPopup
        anchors.centerIn: parent
        width: parent.width * 0.85
        height: parent.height * 0.8
        modal: true
        padding: 20
        onOpened: { logText.text = installer.fullLog(); logView.positionViewAtEnd() }
        background: Rectangle { radius: 16; color: win.raised; border.color: win.line }
        ColumnLayout {
            anchors.fill: parent
            Label { text: "Install log  (F2 or Esc to close)"; color: win.mist; font.weight: Font.DemiBold }
            ScrollView {
                id: logView
                Layout.fillWidth: true; Layout.fillHeight: true
                function positionViewAtEnd() { ScrollBar.vertical.position = 1.0 - ScrollBar.vertical.size }
                TextArea {
                    id: logText
                    readOnly: true
                    color: win.muted
                    font.family: "monospace"; font.pixelSize: 13
                    background: null
                    Connections { target: installer; function onLogLine(line) { if (logPopup.visible) logText.append(line) } }
                }
            }
        }
    }
}
