// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte
//
// Welcome to Klevix: a full-window wizard. The intro animation plays once,
// then the steps follow with a slim progress bar on top and Back / Continue
// at the bottom. Enter continues; Escape never closes or undoes anything.

import QtQuick
import QtQuick.Layouts
import org.klevix.ui

AppWindow {
    id: window

    title: "Welcome to Klevix"
    width: 1000
    height: 680
    minimumWidth: 1000
    minimumHeight: 680

    pageKeys: ["intro", "look", "apps", "migrate", "privacy", "account", "done"]
    currentPage: "intro"

    readonly property var steps: ({
        intro: { file: "StepIntro.qml", label: "Welcome" },
        look: { file: "StepLook.qml", label: "Look" },
        apps: { file: "StepApps.qml", label: "Apps" },
        migrate: { file: "StepMigrate.qml", label: "Your files" },
        privacy: { file: "StepPrivacy.qml", label: "Privacy" },
        account: { file: "StepAccount.qml", label: "Account" },
        done: { file: "StepDone.qml", label: "Ready" }
    })
    // The steps in order; "Move from Windows" only when there is a Windows drive
    // (or it was opened directly with --page migrate).
    readonly property var flow: pageKeys.filter(k => k !== "migrate" || Wizard.showMigrate)
    readonly property int index: Math.max(0, flow.indexOf(currentPage))
    readonly property int lastIndex: flow.length - 1
    readonly property bool onIntro: currentPage === "intro"
    property int direction: 1
    // The intro animation has been seen: closing the window now ends the first run.
    property bool introSeen: Theme.lite
    property bool waitingForPrivacy: false

    function go(i) {
        i = Math.max(0, Math.min(lastIndex, i))
        direction = i >= index ? 1 : -1
        currentPage = flow[i]
    }

    function next() {
        if (waitingForPrivacy) return
        switch (currentPage) {
        case "apps":
            Wizard.startInstalls()
            break
        case "privacy":
            if (Wizard.applyPrivacy()) {
                waitingForPrivacy = true
                return
            }
            break
        case "account":
            if (Api.loginState === "starting" || Api.loginState === "waiting") Api.cancelSignIn()
            break
        case "done":
            finish()
            return
        }
        go(index + 1)
    }

    function back() {
        if (waitingForPrivacy || index === 0) return
        if (currentPage === "account" && (Api.loginState === "starting" || Api.loginState === "waiting"))
            Api.cancelSignIn()
        go(index - 1)
    }

    function finish() {
        Welcome.markDone()
        if (Wizard.pending > 0) {
            // Let the app installs finish without the window.
            Wizard.quitWhenIdle = true
            window.hide()
        } else {
            Qt.quit()
        }
    }

    function openCenter() {
        if (!Desktop.launch("org.klevix.center") && Desktop.hasProgram("klevix-center"))
            Desktop.startDetached("klevix-center", [])
    }

    onCurrentPageChanged: {
        if (currentPage === "migrate") Wizard.migrateOpened = true
        if (!onIntro) {
            introSeen = true
            intro.active = false
        }
        stepLoader.load()
    }

    onClosing: close => {
        if (introSeen) Welcome.markDone()
        if (Wizard.pending > 0) {
            close.accepted = false
            Wizard.quitWhenIdle = true
            window.hide()
        }
    }

    Connections {
        target: Wizard
        function onAdvance() { window.next() }
        function onPrivacyDone(ok) {
            window.waitingForPrivacy = false
            if (ok) window.go(window.index + 1)
        }
    }

    FocusScope {
        id: root
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                window.next()
                event.accepted = true
            } else if (event.key === Qt.Key_Escape) {
                event.accepted = true
            } else if (event.key === Qt.Key_Left && (event.modifiers & Qt.AltModifier)) {
                window.back()
                event.accepted = true
            }
        }

        // ---- Top: logo and progress -----------------------------------
        Item {
            id: top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 76
            opacity: window.onIntro ? 0 : 1
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.slow } }

            Image {
                anchors.left: parent.left
                anchors.leftMargin: 36
                anchors.verticalCenter: parent.verticalCenter
                source: Theme.dark ? "qrc:/qt/qml/org/klevix/ui/assets/klevix-logo-horizontal-on-dark.svg"
                                   : "qrc:/qt/qml/org/klevix/ui/assets/klevix-logo-horizontal-on-light.svg"
                height: 22
                sourceSize.height: 44
                fillMode: Image.PreserveAspectFit
                Accessible.role: Accessible.Graphic
                Accessible.name: "Klevix"
            }

            StepProgress {
                anchors.centerIn: parent
                count: window.lastIndex
                current: window.index - 1
                label: window.steps[window.currentPage].label
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: 36
                anchors.verticalCenter: parent.verticalCenter
                text: window.index + " of " + window.lastIndex
                color: Theme.textFaint
                font.pixelSize: Theme.textBody
                font.features: { "tnum": 1 }
                Accessible.ignored: true
            }
        }

        // ---- The step ---------------------------------------------------
        Item {
            id: stage
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: window.onIntro ? parent.top : top.bottom
            anchors.bottom: window.onIntro ? parent.bottom : footer.top
            clip: true

            Loader {
                id: stepLoader
                width: Math.min(760, stage.width - 72)
                height: stage.height - 8
                x: (stage.width - width) / 2
                y: 8
                focus: true

                function load() {
                    source = Qt.resolvedUrl(window.steps[window.currentPage].file)
                }
                Component.onCompleted: load()
                onLoaded: if (Theme.normal > 0 && !window.onIntro) enter.restart()

                ParallelAnimation {
                    id: enter
                    NumberAnimation {
                        target: stepLoader.item; property: "opacity"
                        from: 0; to: 1; duration: Theme.slow; easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: stepLoader.item; property: "x"
                        from: 28 * window.direction; to: 0; duration: Theme.slow; easing.type: Easing.OutCubic
                    }
                }
            }
        }

        // ---- Bottom: Back and Continue -------------------------------------
        Item {
            id: footer
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 84
            opacity: window.onIntro ? 0 : 1
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.slow } }

            Rectangle {
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: stepLoader.width
                height: 1
                color: Theme.line
            }

            RowLayout {
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 2
                x: stepLoader.x
                width: stepLoader.width
                spacing: 10

                KButton {
                    kind: "ghost"
                    text: "Back"
                    iconName: "go-previous-symbolic"
                    enabled: !window.waitingForPrivacy
                    onClicked: window.back()
                }

                Item { Layout.fillWidth: true }

                KButton {
                    visible: window.currentPage === "done"
                    text: "Open Klevix Center"
                    iconName: "speedometer-symbolic"
                    onClicked: window.openCenter()
                }

                KButton {
                    id: primary
                    kind: (window.currentPage === "account" && !Api.signedIn)
                          || (window.currentPage === "migrate" && !Wizard.migrateStarted) ? "secondary" : "primary"
                    implicitHeight: 40
                    leftPadding: 22
                    rightPadding: 22
                    busy: window.waitingForPrivacy
                    text: {
                        switch (window.currentPage) {
                        case "apps":
                            return Wizard.selectedCount === 0 ? "Skip"
                                 : Wizard.selectedCount === 1 ? "Install 1 app" : "Install " + Wizard.selectedCount + " apps"
                        case "migrate":
                            return Wizard.migrateStarted ? "Continue" : "Skip"
                        case "account":
                            return Api.signedIn ? "Continue" : "Skip for now"
                        case "done":
                            return "Start using Klevix"
                        }
                        return "Continue"
                    }
                    onClicked: window.next()
                }
            }
        }

        Toast {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 100
        }

        // ---- The intro animation (skipped in lite mode) ---------------------
        Loader {
            id: intro
            anchors.fill: parent
            z: 10
            active: !Theme.lite
            sourceComponent: Rectangle {
                id: curtain
                // The animation is drawn on Night; it fades into the window.
                color: Theme.night

                AnimatedImage {
                    id: anim
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -12
                    width: 480
                    height: 177
                    source: "qrc:/qt/qml/org/klevix/welcome/assets/klevix-intro-on-dark.gif"
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    playing: true
                    Accessible.role: Accessible.Animation
                    Accessible.name: "Klevix"
                    // The GIF loops; hold its last frame.
                    onCurrentFrameChanged: if (frameCount > 0 && currentFrame === frameCount - 1) playing = false
                }

                Timer {
                    interval: 1700
                    running: true
                    onTriggered: fade.start()
                }
                NumberAnimation {
                    id: fade
                    target: curtain
                    property: "opacity"
                    to: 0
                    duration: 450
                    easing.type: Easing.InOutQuad
                    onFinished: {
                        window.introSeen = true
                        intro.active = false
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: fade.start()
                }
            }
        }
    }
}
