// ─────────────────────────────────────────────────────────────────────────────
// SidePanelContent.qml — Contenido principal del nuevo Side Panel
// ─────────────────────────────────────────────────────────────────────────────

import "."
import "submenus"
import "components"

import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Bluetooth

Rectangle {
    id: panelRoot
    clip: true

    signal closeRequested()

    property int activePage: 0
    onActivePageChanged: {
        if (activePage !== 0) {
            snapFinishAllCloseAnims()
        }
        mainContentLayer.opacity = Qt.binding(function() { return panelRoot.activePage === 0 ? 1 : 0 })
    }

    Component.onCompleted: NotificationStore.markAllRead()
    onVisibleChanged: if (visible) NotificationStore.markAllRead()

    property bool wifiMenuOpen: false
    property var  wifiButtonGeom: ({ x: 16, y: 100, width: 184, height: 52 })
    property bool btMenuOpen: false
    property var  btButtonGeom: ({ x: 200, y: 100, width: 184, height: 52 })
    property bool morphingBtCardElevated: false
    readonly property color btOnColor: Theme.accent
    readonly property color activeBtColor: btEnabled ? btOnColor : wifiOffColor

    property bool volMenuOpen: false
    property var  volButtonGeom: ({ x: 260, y: 160, width: 38, height: 38 })
    property bool morphingVolCardElevated: false
    readonly property color activeVolColor: wifiOffColor

    property bool privacyMenuOpen: false
    readonly property bool anySubmenuOpen: wifiMenuOpen || btMenuOpen || volMenuOpen || privacyMenuOpen || recordingMenuOpen

    property real topSectionHeight: 220
    property var  privacyGeom: ({ x: 16, y: 16, width: panelRoot.width - 32, height: 220 })
    property bool morphingPrivacyCardElevated: false

    // ── LUZ NOCTURNA / HYPRSUNSET SYNCHRONIZATION ──────────────────────────
    property var currentTime: new Date()
    Timer {
        interval: 5000
        running: true
        repeat: true
        onTriggered: panelRoot.currentTime = new Date()
    }

    readonly property bool nightlightScheduledActive: {
        var startH = DisplaysState.sunsetStartHour
        var startM = DisplaysState.sunsetStartMin
        var endH   = DisplaysState.sunsetEndHour
        var endM   = DisplaysState.sunsetEndMin
        var now    = panelRoot.currentTime
        var curM   = now.getHours() * 60 + now.getMinutes()
        var startMins = startH * 60 + startM
        var endMins   = endH * 60 + endM

        if (startMins === endMins) return true
        if (startMins < endMins) {
            return curM >= startMins && curM < endMins
        } else {
            return curM >= startMins || curM < endMins
        }
    }

    readonly property bool nightlightActive: {
        if (!DisplaysState.sunsetEnabled) return false
        if (!DisplaysState.sunsetScheduled) return true
        return nightlightScheduledActive
    }

    readonly property string nightlightSubtitle: {
        if (!DisplaysState.sunsetEnabled || !DisplaysState.sunsetScheduled) return ""
        var pad = function(n) { return (n < 10 ? "0" : "") + n }
        if (nightlightActive) {
            var endTimeStr = pad(DisplaysState.sunsetEndHour) + ":" + pad(DisplaysState.sunsetEndMin)
            return I18n.t("applets.quicksettings.until_time", "Hasta las %1").replace("%1", endTimeStr)
        } else {
            var startTimeStr = pad(DisplaysState.sunsetStartHour) + ":" + pad(DisplaysState.sunsetStartMin)
            return I18n.t("applets.quicksettings.at_time", "A las %1").replace("%1", startTimeStr)
        }
    }

    readonly property bool recordingActive: RecordingState.recording
    property bool recordingMenuOpen: false
    property var  recordingButtonGeom: ({ x: 200, y: 160, width: 184, height: 52 })
    property bool morphingRecordCardElevated: false

    // ── ESTADO Y ANIMACIONES DE NOTIFICACIONES (Reutilizado de NotificationApplet.qml)
    property int  draggingNid: -1
    property real draggingOffset: 0
    property bool clearingAll: false
    property int  draggingListIndex: {
        if (draggingNid === -1) return -1
        var c = NotificationStore.model.count
        for (var i = 0; i < c; i++) {
            if (NotificationStore.model.get(i).notifId === draggingNid) return i
        }
        return -1
    }

    Timer {
        id: _postDragGuard
        interval: 700
        running: false
        repeat: false
    }

    Connections {
        target: panelRoot
        function onDraggingNidChanged() {
            if (panelRoot.draggingNid === -1) {
                _postDragGuard.restart()
            }
        }
    }

    // Trackers Pipewire para slider de volumen
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real volumeLevel: sink?.audio?.volume ?? 0.0
    readonly property bool volumeMuted: sink?.audio?.muted ?? false

    // Bluetooth
    readonly property BluetoothAdapter btAdapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: btAdapter?.enabled ?? false

    // ── FONDO GENERAL DEL PANEL ──────────────────────────────────────────────
    // Utiliza el color y opacidad de los applets definidos en BarStyleConfig
    topLeftRadius: 24
    bottomLeftRadius: 24
    topRightRadius: 0
    bottomRightRadius: 0

    color: BarStyleConfig.appletBgColor
    border.width: 1
    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

    // Colores dinámicos uniformes para Wi-Fi (solamente 2 estados ON / OFF con 100% opacidad)
    readonly property color wifiOnColor: Theme.accent
    readonly property color wifiOffColor: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1.0, Theme.surface.hsvValue + 0.14), 1.0)
    readonly property color activeWifiColor: WifiState.wifiEnabled ? wifiOnColor : wifiOffColor
    property bool morphingCardElevated: false

    Process {
        id: toggleWifiRadioProc
        command: ["/bin/sh", "-c", "echo"]
        running: false
    }

    function toggleWifiRadio() {
        var newState = !WifiState.wifiEnabled
        WifiState.wifiEnabled = newState
        toggleWifiRadioProc.command = ["/bin/sh", "-c", newState ? "LC_ALL=C nmcli radio wifi on 2>&1" : "LC_ALL=C nmcli radio wifi off 2>&1"]
        toggleWifiRadioProc.running = false
        toggleWifiRadioProc.running = true
    }

    // ─────────────────────────────────────────────────────────────────────────
    // FUNCIONES Y ANIMACIONES SEQUENTIALES PARA ABRIR Y CERRAR EL MENÚ WIFI
    // ─────────────────────────────────────────────────────────────────────────
    function updateWifiGeom() {
        if (panelRoot.activePage !== 0) return
        if (typeof wifiButton === "undefined" || !wifiButton || !panelRoot) return
        var pt = wifiButton.mapToItem(panelRoot, 0, 0)
        if (pt && wifiButton.width > 0) {
            panelRoot.wifiButtonGeom = {
                x: pt.x,
                y: pt.y,
                width: wifiButton.width,
                height: wifiButton.height
            }
        }
    }

    function openWifiMenu() {
        if (wifiMenuOpen) return
        snapFinishAllCloseAnims()
        updateWifiGeom()
        wifiMenuOpen = true
        morphingCardElevated = true
        closeWifiMenuAnim.stop()
        morphingWifiCard.x = wifiButtonGeom.x
        morphingWifiCard.y = wifiButtonGeom.y
        morphingWifiCard.width = wifiButtonGeom.width
        morphingWifiCard.height = wifiButtonGeom.height
        morphingWifiCard.radius = 16
        mainContentLayer.enabled = false
        morphingWifiCard.visible = true
        openWifiMenuAnim.restart()
    }

    function closeWifiMenu() {
        if (!wifiMenuOpen) return
        wifiMenuOpen = false
        openWifiMenuAnim.stop()
        closeWifiMenuAnim.restart()
    }

    // ── Cancelar instantáneamente TODAS las animaciones de cierre activas ──
    // Snap las tarjetas a su estado reposo y bajar z para que no se superpongan
    // con la nueva tarjeta que se va a abrir.
    function snapFinishAllCloseAnims() {
        if (closeWifiMenuAnim.running) {
            closeWifiMenuAnim.stop()
            wifiDetailView.visible = false
            wifiDetailView.enabled = false
            wifiCardBtnContent.opacity = 1
            panelRoot.wifiMenuOpen = false
            panelRoot.morphingCardElevated = false
        }
        if (closeBtMenuAnim.running) {
            closeBtMenuAnim.stop()
            btDetailView.visible = false
            btDetailView.enabled = false
            btCardBtnContent.opacity = 1
            panelRoot.btMenuOpen = false
            panelRoot.morphingBtCardElevated = false
        }
        if (closeVolMenuAnim.running) {
            closeVolMenuAnim.stop()
            volDetailView.visible = false
            volDetailView.enabled = false
            volCardBtnContent.opacity = 1
            panelRoot.volMenuOpen = false
            panelRoot.morphingVolCardElevated = false
        }
        if (closePrivacyMenuAnim.running) {
            closePrivacyMenuAnim.stop()
            privacyDetailView.visible = false
            privacyDetailView.enabled = false
            morphingPrivacyCard.opacity = 0
            morphingPrivacyCard.visible = false
            panelRoot.privacyMenuOpen = false
            panelRoot.morphingPrivacyCardElevated = false
        }
        if (closeRecordingMenuAnim.running) {
            closeRecordingMenuAnim.stop()
            recordingDetailView.visible = false
            recordingDetailView.enabled = false
            morphingRecordCard.opacity = 0
            morphingRecordCard.visible = false
            panelRoot.recordingMenuOpen = false
            panelRoot.morphingRecordCardElevated = false
        }
    }

    function resetSubmenus() {
        openWifiMenuAnim.stop()
        closeWifiMenuAnim.stop()
        wifiMenuOpen = false
        morphingCardElevated = false
        wifiDetailView.opacity = 0
        wifiDetailView.visible = false
        wifiDetailView.enabled = false
        wifiCardBtnContent.opacity = 1
        morphingWifiCard.visible = true
        morphingWifiCard.x = wifiButtonGeom.x
        morphingWifiCard.y = wifiButtonGeom.y
        morphingWifiCard.width = wifiButtonGeom.width
        morphingWifiCard.height = wifiButtonGeom.height
        morphingWifiCard.radius = 16

        openBtMenuAnim.stop()
        closeBtMenuAnim.stop()
        btMenuOpen = false
        morphingBtCardElevated = false
        btDetailView.opacity = 0
        btDetailView.visible = false
        btDetailView.enabled = false
        btCardBtnContent.opacity = 1
        morphingBtCard.visible = true
        morphingBtCard.x = btButtonGeom.x
        morphingBtCard.y = btButtonGeom.y
        morphingBtCard.width = btButtonGeom.width
        morphingBtCard.height = btButtonGeom.height
        morphingBtCard.radius = 16

        openVolMenuAnim.stop()
        closeVolMenuAnim.stop()
        volMenuOpen = false
        morphingVolCardElevated = false
        volDetailView.opacity = 0
        volDetailView.visible = false
        volDetailView.enabled = false
        volCardBtnContent.opacity = 1
        morphingVolCard.visible = true
        morphingVolCard.x = volButtonGeom.x
        morphingVolCard.y = volButtonGeom.y
        morphingVolCard.width = volButtonGeom.width
        morphingVolCard.height = volButtonGeom.height
        morphingVolCard.radius = 16

        openPrivacyMenuAnim.stop()
        closePrivacyMenuAnim.stop()
        privacyMenuOpen = false
        morphingPrivacyCardElevated = false
        privacyDetailView.opacity = 0
        privacyDetailView.visible = false
        privacyDetailView.enabled = false
        morphingPrivacyCard.opacity = 0
        morphingPrivacyCard.visible = false
        morphingPrivacyCard.x = panelRoot.width - 40
        morphingPrivacyCard.y = 16
        morphingPrivacyCard.width = 24
        morphingPrivacyCard.height = 24
        morphingPrivacyCard.radius = 12

        openRecordingMenuAnim.stop()
        closeRecordingMenuAnim.stop()
        recordingMenuOpen = false
        morphingRecordCardElevated = false
        recordingDetailView.opacity = 0
        recordingDetailView.visible = false
        recordingDetailView.enabled = false
        recordingCardBtnContent.opacity = 1
        morphingRecordCard.visible = false
        morphingRecordCard.x = recordingButtonGeom.x
        morphingRecordCard.y = recordingButtonGeom.y
        morphingRecordCard.width = recordingButtonGeom.width
        morphingRecordCard.height = recordingButtonGeom.height
        morphingRecordCard.radius = 16

        mainContentLayer.opacity = 1
        mainContentLayer.enabled = true
        topSectionGroup.opacity = 1
        activePage = 0
    }

    Timer {
        id: pageSwitchSubmenuTimer
        interval: 280
        repeat: false
        property string pendingSubmenu: ""
        onTriggered: {
            var clean = pendingSubmenu
            if (clean === "wifi" || clean === "network" || clean === "red") {
                openWifiMenu()
            } else if (clean === "bluetooth" || clean === "bt") {
                openBtMenu()
            } else if (clean === "volume" || clean === "audio" || clean === "sound" || clean === "vol" || clean === "mixer") {
                openVolMenu()
            } else if (clean === "privacy" || clean === "privacidad") {
                openPrivacyMenu()
            }
        }
    }

    function openSubmenuByName(name) {
        if (!name) return
        var clean = name.toString().toLowerCase().trim()
        if (clean === "calendar" || clean === "calendario" || clean === "clock" || clean === "reloj") {
            resetSubmenus()
            activePage = 1
            return
        }
        if (panelRoot.activePage !== 0) {
            resetSubmenus()
            panelRoot.activePage = 0
            pageSwitchSubmenuTimer.pendingSubmenu = clean
            pageSwitchSubmenuTimer.restart()
            return
        }
        if (clean === "wifi" || clean === "network" || clean === "red") {
            openWifiMenu()
        } else if (clean === "bluetooth" || clean === "bt") {
            openBtMenu()
        } else if (clean === "volume" || clean === "audio" || clean === "sound" || clean === "vol" || clean === "mixer") {
            openVolMenu()
        } else if (clean === "privacy" || clean === "privacidad") {
            openPrivacyMenu()
        } else if (clean === "recording" || clean === "grabacion" || clean === "rec") {
            openRecordingMenu()
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // FUNCIONES Y ANIMACIONES PARA EL MENÚ PRIVACIDAD
    // ─────────────────────────────────────────────────────────────────────────
    function updatePrivacyGeom() {
        if (panelRoot.activePage !== 0) return
        var h = Math.max(panelRoot.topSectionHeight, (privacyDetailView && privacyDetailView.implicitHeight > 0) ? privacyDetailView.implicitHeight : 0)
        panelRoot.privacyGeom = {
            x: 16,
            y: 16,
            width: Math.max(300, panelRoot.width - 32),
            height: h
        }
    }

    function openPrivacyMenu() {
        if (privacyMenuOpen) return
        snapFinishAllCloseAnims()
        privacyMenuOpen = true
        morphingPrivacyCardElevated = true
        closePrivacyMenuAnim.stop()
        morphingPrivacyCard.x = panelRoot.width - 40
        morphingPrivacyCard.y = 16
        morphingPrivacyCard.width = 24
        morphingPrivacyCard.height = 24
        morphingPrivacyCard.radius = 12
        morphingPrivacyCard.opacity = 0
        morphingPrivacyCard.visible = true
        updatePrivacyGeom()
        openPrivacyMenuAnim.restart()
    }

    function updateRecordingGeom() {
        if (panelRoot.activePage !== 0) return
        if (typeof recordingButton === "undefined" || !recordingButton) return
        var pt = recordingButton.mapToItem(panelRoot, 0, 0)
        if (pt && recordingButton.width > 0) {
            panelRoot.recordingButtonGeom = {
                x: pt.x,
                y: pt.y,
                width: recordingButton.width,
                height: recordingButton.height
            }
        }
    }

    function openRecordingMenu() {
        if (recordingMenuOpen) return
        snapFinishAllCloseAnims()
        recordingMenuOpen = true
        morphingRecordCardElevated = true
        closeRecordingMenuAnim.stop()
        morphingRecordCard.x = panelRoot.recordingButtonGeom.x
        morphingRecordCard.y = panelRoot.recordingButtonGeom.y
        morphingRecordCard.width = panelRoot.recordingButtonGeom.width
        morphingRecordCard.height = panelRoot.recordingButtonGeom.height
        morphingRecordCard.radius = 16
        morphingRecordCard.opacity = 1
        morphingRecordCard.visible = true
        updateRecordingGeom()
        openRecordingMenuAnim.restart()
    }

    function closeRecordingMenu() {
        if (!recordingMenuOpen) return
        recordingMenuOpen = false
        openRecordingMenuAnim.stop()
        closeRecordingMenuAnim.restart()
    }

    SequentialAnimation {
        id: openPrivacyMenuAnim

        ScriptAction {
            script: {
                mainContentLayer.enabled = false
                morphingPrivacyCard.visible = true
                privacyDetailView.visible = true
                privacyDetailView.enabled = true
                privacyDetailView.opacity = 0
            }
        }

        ParallelAnimation {
            SpringAnimation { target: morphingPrivacyCard; property: "x"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingPrivacyCard; property: "y"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingPrivacyCard; property: "width"; to: panelRoot.width - 32; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingPrivacyCard; property: "height"; to: panelRoot.privacyGeom.height; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingPrivacyCard; property: "radius"; to: 20; spring: 5.5; damping: 0.42; epsilon: 0.25 }

            NumberAnimation { target: morphingPrivacyCard; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }

            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation {
                    target: privacyDetailView
                    property: "opacity"
                    to: 1
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    SequentialAnimation {
        id: closePrivacyMenuAnim

        ScriptAction {
            script: {
                privacyDetailView.enabled = false
                topSectionGroup.opacity = 1
            }
        }

        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation {
                    target: privacyDetailView
                    property: "opacity"
                    to: 0
                    duration: 80
                    easing.type: Easing.OutCubic
                }
                ScriptAction {
                    script: {
                        privacyDetailView.visible = false
                    }
                }
            }

            SpringAnimation { target: morphingPrivacyCard; property: "x"; to: panelRoot.width - 40; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingPrivacyCard; property: "y"; to: 16; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingPrivacyCard; property: "width"; to: 24; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingPrivacyCard; property: "height"; to: 24; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingPrivacyCard; property: "radius"; to: 12; spring: 6.0; damping: 0.45; epsilon: 0.08 }

            NumberAnimation { target: morphingPrivacyCard; property: "opacity"; to: 0; duration: 180; easing.type: Easing.OutCubic }
        }

        ScriptAction {
            script: {
                privacyDetailView.visible = false
                privacyDetailView.enabled = false
                morphingPrivacyCard.visible = false
                mainContentLayer.enabled = true
                panelRoot.privacyMenuOpen = false
                panelRoot.morphingPrivacyCardElevated = false
            }
        }
    }

    SequentialAnimation {
        id: openRecordingMenuAnim

        ScriptAction {
            script: {
                mainContentLayer.enabled = false
                morphingRecordCard.visible = true
                recordingCardBtnContent.opacity = 1
                recordingDetailView.visible = true
                recordingDetailView.enabled = true
                recordingDetailView.opacity = 0
            }
        }

        ParallelAnimation {
            SpringAnimation { target: morphingRecordCard; property: "x"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingRecordCard; property: "y"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingRecordCard; property: "width"; to: panelRoot.width - 32; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingRecordCard; property: "height"; to: panelRoot.topSectionHeight; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingRecordCard; property: "radius"; to: 20; spring: 5.5; damping: 0.42; epsilon: 0.25 }

            NumberAnimation { target: morphingRecordCard; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation { target: topSectionGroup; property: "opacity"; to: 0; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation { target: recordingCardBtnContent; property: "opacity"; to: 0; duration: 120; easing.type: Easing.OutCubic }

            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation {
                    target: recordingDetailView
                    property: "opacity"
                    to: 1
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    SequentialAnimation {
        id: closeRecordingMenuAnim

        ScriptAction {
            script: {
                recordingDetailView.enabled = false
            }
        }

        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation {
                    target: recordingDetailView
                    property: "opacity"
                    to: 0
                    duration: 80
                    easing.type: Easing.OutCubic
                }
                ScriptAction {
                    script: {
                        recordingDetailView.visible = false
                    }
                }
            }

            SpringAnimation { target: morphingRecordCard; property: "x"; to: panelRoot.recordingButtonGeom.x; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingRecordCard; property: "y"; to: panelRoot.recordingButtonGeom.y; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingRecordCard; property: "width"; to: panelRoot.recordingButtonGeom.width; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingRecordCard; property: "height"; to: panelRoot.recordingButtonGeom.height; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingRecordCard; property: "radius"; to: 16; spring: 6.0; damping: 0.45; epsilon: 0.08 }

            SequentialAnimation {
                PauseAnimation { duration: 40 }
                NumberAnimation {
                    target: topSectionGroup
                    property: "opacity"
                    to: 1
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            SequentialAnimation {
                PauseAnimation { duration: 60 }
                NumberAnimation { target: recordingCardBtnContent; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }
            }
        }

        ScriptAction {
            script: {
                recordingDetailView.visible = false
                recordingDetailView.enabled = false
                morphingRecordCard.visible = false
                recordingCardBtnContent.opacity = 1
                topSectionGroup.opacity = 1
                mainContentLayer.enabled = true
                panelRoot.recordingMenuOpen = false
                panelRoot.morphingRecordCardElevated = false
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // FUNCIONES Y ANIMACIONES SEQUENTIALES PARA ABRIR Y CERRAR EL MENÚ AUDIO
    // ─────────────────────────────────────────────────────────────────────────
    function updateVolGeom() {
        if (panelRoot.activePage !== 0) return
        if (typeof volChevronBtn === "undefined" || !volChevronBtn || !panelRoot) return
        var pt = volChevronBtn.mapToItem(panelRoot, 0, 0)
        if (pt && volChevronBtn.width > 0) {
            panelRoot.volButtonGeom = {
                x: pt.x,
                y: pt.y,
                width: volChevronBtn.width,
                height: volChevronBtn.height
            }
        }
    }

    function openVolMenu() {
        if (volMenuOpen) return
        snapFinishAllCloseAnims()
        updateVolGeom()
        volMenuOpen = true
        morphingVolCardElevated = true
        closeVolMenuAnim.stop()
        morphingVolCard.x = volButtonGeom.x
        morphingVolCard.y = volButtonGeom.y
        morphingVolCard.width = volButtonGeom.width
        morphingVolCard.height = volButtonGeom.height
        morphingVolCard.radius = 14
        mainContentLayer.enabled = false
        morphingVolCard.visible = true
        openVolMenuAnim.restart()
    }

    function closeVolMenu() {
        if (!volMenuOpen) return
        volMenuOpen = false
        openVolMenuAnim.stop()
        closeVolMenuAnim.restart()
    }

    SequentialAnimation {
        id: openVolMenuAnim

        ScriptAction {
            script: {
                mainContentLayer.enabled = false
                morphingVolCard.visible = true
                volDetailView.visible = true
                volDetailView.enabled = true
                volDetailView.opacity = 0
            }
        }

        ParallelAnimation {
            SpringAnimation { target: morphingVolCard; property: "x"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingVolCard; property: "y"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingVolCard; property: "width"; to: Math.max(300, panelRoot.width - 32); spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingVolCard; property: "height"; to: Math.max(400, panelRoot.height - 32); spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingVolCard; property: "radius"; to: 22; spring: 5.5; damping: 0.42; epsilon: 0.25 }

            NumberAnimation { target: mainContentLayer; property: "opacity"; to: 0; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation { target: volCardBtnContent; property: "opacity"; to: 0; duration: 120; easing.type: Easing.OutCubic }

            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation {
                    target: volDetailView
                    property: "opacity"
                    to: 1
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    SequentialAnimation {
        id: closeVolMenuAnim

        ScriptAction {
            script: {
                volDetailView.enabled = false
                mainContentLayer.enabled = true
            }
        }

        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation {
                    target: volDetailView
                    property: "opacity"
                    to: 0
                    duration: 80
                    easing.type: Easing.OutCubic
                }
                ScriptAction {
                    script: {
                        volDetailView.visible = false
                    }
                }
            }

            SpringAnimation { target: morphingVolCard; property: "x"; to: panelRoot.volButtonGeom.x; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingVolCard; property: "y"; to: panelRoot.volButtonGeom.y; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingVolCard; property: "width"; to: panelRoot.volButtonGeom.width; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingVolCard; property: "height"; to: panelRoot.volButtonGeom.height; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingVolCard; property: "radius"; to: 14; spring: 6.0; damping: 0.45; epsilon: 0.08 }

            SequentialAnimation {
                PauseAnimation { duration: 40 }
                NumberAnimation {
                    target: mainContentLayer
                    property: "opacity"
                    to: 1
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            SequentialAnimation {
                PauseAnimation { duration: 60 }
                NumberAnimation { target: volCardBtnContent; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }
            }
        }

        ScriptAction {
            script: {
                volDetailView.visible = false
                volDetailView.enabled = false
                morphingVolCard.visible = true
                volCardBtnContent.opacity = 1
                mainContentLayer.opacity = 1
                mainContentLayer.enabled = true
                panelRoot.volMenuOpen = false
                panelRoot.morphingVolCardElevated = false
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // FUNCIONES Y ANIMACIONES SEQUENTIALES PARA ABRIR Y CERRAR EL MENÚ BLUETOOTH
    // ─────────────────────────────────────────────────────────────────────────
    function updateBtGeom() {
        if (panelRoot.activePage !== 0) return
        if (typeof btButton === "undefined" || !btButton || !panelRoot) return
        var pt = btButton.mapToItem(panelRoot, 0, 0)
        if (pt && btButton.width > 0) {
            panelRoot.btButtonGeom = {
                x: pt.x,
                y: pt.y,
                width: btButton.width,
                height: btButton.height
            }
        }
    }

    function openBtMenu() {
        if (btMenuOpen) return
        snapFinishAllCloseAnims()
        updateBtGeom()
        btMenuOpen = true
        morphingBtCardElevated = true
        closeBtMenuAnim.stop()
        morphingBtCard.x = btButtonGeom.x
        morphingBtCard.y = btButtonGeom.y
        morphingBtCard.width = btButtonGeom.width
        morphingBtCard.height = btButtonGeom.height
        morphingBtCard.radius = 16
        mainContentLayer.enabled = false
        morphingBtCard.visible = true
        openBtMenuAnim.restart()
    }

    function closeBtMenu() {
        if (!btMenuOpen) return
        btMenuOpen = false
        openBtMenuAnim.stop()
        closeBtMenuAnim.restart()
    }

    SequentialAnimation {
        id: openBtMenuAnim

        ScriptAction {
            script: {
                mainContentLayer.enabled = false
                morphingBtCard.visible = true
                btDetailView.visible = true
                btDetailView.enabled = true
                btDetailView.opacity = 0
            }
        }

        ParallelAnimation {
            SpringAnimation { target: morphingBtCard; property: "x"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingBtCard; property: "y"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingBtCard; property: "width"; to: Math.max(300, panelRoot.width - 32); spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingBtCard; property: "height"; to: Math.max(400, panelRoot.height - 32); spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingBtCard; property: "radius"; to: 22; spring: 5.5; damping: 0.42; epsilon: 0.25 }

            NumberAnimation { target: mainContentLayer; property: "opacity"; to: 0; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation { target: btCardBtnContent; property: "opacity"; to: 0; duration: 120; easing.type: Easing.OutCubic }

            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation {
                    target: btDetailView
                    property: "opacity"
                    to: 1
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    SequentialAnimation {
        id: closeBtMenuAnim

        ScriptAction {
            script: {
                btDetailView.enabled = false
                mainContentLayer.enabled = true
            }
        }

        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation {
                    target: btDetailView
                    property: "opacity"
                    to: 0
                    duration: 80
                    easing.type: Easing.OutCubic
                }
                ScriptAction {
                    script: {
                        btDetailView.visible = false
                    }
                }
            }

            SpringAnimation { target: morphingBtCard; property: "x"; to: panelRoot.btButtonGeom.x; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingBtCard; property: "y"; to: panelRoot.btButtonGeom.y; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingBtCard; property: "width"; to: panelRoot.btButtonGeom.width; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingBtCard; property: "height"; to: panelRoot.btButtonGeom.height; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingBtCard; property: "radius"; to: 16; spring: 6.0; damping: 0.45; epsilon: 0.08 }

            SequentialAnimation {
                PauseAnimation { duration: 40 }
                NumberAnimation {
                    target: mainContentLayer
                    property: "opacity"
                    to: 1
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            SequentialAnimation {
                PauseAnimation { duration: 60 }
                NumberAnimation { target: btCardBtnContent; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }
            }
        }

        ScriptAction {
            script: {
                btDetailView.visible = false
                btDetailView.enabled = false
                morphingBtCard.visible = true
                btCardBtnContent.opacity = 1
                mainContentLayer.opacity = 1
                mainContentLayer.enabled = true
                panelRoot.btMenuOpen = false
                panelRoot.morphingBtCardElevated = false
            }
        }
    }

    SequentialAnimation {
        id: openWifiMenuAnim

        ScriptAction {
            script: {
                mainContentLayer.enabled = false
                morphingWifiCard.visible = true
                wifiDetailView.visible = true
                wifiDetailView.enabled = true
                wifiDetailView.opacity = 0
            }
        }

        ParallelAnimation {
            SpringAnimation { target: morphingWifiCard; property: "x"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingWifiCard; property: "y"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingWifiCard; property: "width"; to: Math.max(300, panelRoot.width - 32); spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingWifiCard; property: "height"; to: Math.max(400, panelRoot.height - 32); spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: morphingWifiCard; property: "radius"; to: 22; spring: 5.5; damping: 0.42; epsilon: 0.25 }

            NumberAnimation { target: mainContentLayer; property: "opacity"; to: 0; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation { target: wifiCardBtnContent; property: "opacity"; to: 0; duration: 120; easing.type: Easing.OutCubic }

            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation {
                    target: wifiDetailView
                    property: "opacity"
                    to: 1
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    SequentialAnimation {
        id: closeWifiMenuAnim

        ScriptAction {
            script: {
                wifiDetailView.enabled = false
                mainContentLayer.enabled = true
            }
        }

        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation {
                    target: wifiDetailView
                    property: "opacity"
                    to: 0
                    duration: 80
                    easing.type: Easing.OutCubic
                }
                ScriptAction {
                    script: {
                        wifiDetailView.visible = false
                    }
                }
            }

            SpringAnimation { target: morphingWifiCard; property: "x"; to: panelRoot.wifiButtonGeom.x; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingWifiCard; property: "y"; to: panelRoot.wifiButtonGeom.y; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingWifiCard; property: "width"; to: panelRoot.wifiButtonGeom.width; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingWifiCard; property: "height"; to: panelRoot.wifiButtonGeom.height; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: morphingWifiCard; property: "radius"; to: 16; spring: 6.0; damping: 0.45; epsilon: 0.08 }

            SequentialAnimation {
                PauseAnimation { duration: 40 }
                NumberAnimation {
                    target: mainContentLayer
                    property: "opacity"
                    to: 1
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            SequentialAnimation {
                PauseAnimation { duration: 60 }
                NumberAnimation { target: wifiCardBtnContent; property: "opacity"; to: 1; duration: 140; easing.type: Easing.OutCubic }
            }
        }

        ScriptAction {
            script: {
                wifiDetailView.visible = false
                wifiDetailView.enabled = false
                morphingWifiCard.visible = true
                wifiCardBtnContent.opacity = 1
                mainContentLayer.opacity = 1
                mainContentLayer.enabled = true
                panelRoot.wifiMenuOpen = false
                panelRoot.morphingCardElevated = false
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CAPA PRINCIPAL DE ELEMENTOS (Batería, Ajustes Rápidos, Notificaciones)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: mainContentLayer
        z: 10
        x: panelRoot.activePage === 0 ? 0 : -60
        y: 16
        width: parent.width
        height: parent.height - 44
        opacity: panelRoot.activePage === 0 ? 1 : 0
        visible: opacity > 0
        enabled: panelRoot.activePage === 0

        Behavior on x {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }
        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 16

            // Contenedor de Batería y Ajustes Rápidos (se oculta al abrir Privacidad)
            ColumnLayout {
                id: topSectionGroup
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                spacing: 16
                visible: !panelRoot.privacyMenuOpen

                onImplicitHeightChanged: {
                    if (implicitHeight > 0 && !panelRoot.privacyMenuOpen) {
                        panelRoot.topSectionHeight = implicitHeight
                        panelRoot.updatePrivacyGeom()
                    }
                }

            // ── 1. SECCIÓN DE BATERÍA (Condicional) ─────────────────────────
            // ── 1. SECCIÓN DE BATERÍA (Condicional y Suelta) ─────────────────
            Item {
                id: batteryCard
                Layout.fillWidth: true
                visible: BatteryState.hasBattery
                implicitHeight: visible ? batteryLayout.implicitHeight : 0

                ColumnLayout {
                    id: batteryLayout
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                    }
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: Math.round(BatteryState.percentage) + "%"
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 42; bold: true }
                        }

                        Item { Layout.fillWidth: true }

                        Item {
                            id: pillItem
                            width: 58
                            height: 28
                            Layout.alignment: Qt.AlignVCenter

                            property bool _isCharging: BatteryState.state === 1
                            property bool showHealth: false

                            Timer {
                                id: healthRevertTimer
                                interval: 3000
                                repeat: false
                                onTriggered: pillItem.showHealth = false
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (BatteryState.healthPercentage > 0) {
                                        pillItem.showHealth = !pillItem.showHealth
                                        if (pillItem.showHealth) healthRevertTimer.restart()
                                    }
                                }
                            }

                            ClippingRectangle {
                                anchors.fill: parent
                                radius: height / 2

                                Rectangle {
                                    anchors.fill: parent
                                    color: BatteryState.state === 1
                                        ? Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation, Theme.color1.hsvValue * 0.50, 1)
                                        : Qt.hsva(Theme.color15.hsvHue, Theme.color15.hsvSaturation, Theme.color15.hsvValue * 0.40, 1)
                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                        ColorAnimation { duration: 400 }
                                    }
                                }

                                Rectangle {
                                    id: pillFillRect
                                    width: Math.max(0, Math.min(parent.width, parent.width * (BatteryState.percentage / 100)))
                                    height: parent.height
                                    anchors.left: parent.left
                                    color: BatteryState.state === 1 ? Theme.color1 : Theme.color15
                                    Behavior on width {
                                        enabled: Theme.animationsEnabled
                                        NumberAnimation { duration: 600; easing.type: Easing.InOutQuad }
                                    }
                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                        ColorAnimation { duration: 400 }
                                    }
                                }

                                // Split-zone (misma técnica que en BatteryApplet.qml)
                                Item {
                                    id: splitZone
                                    anchors.fill: parent

                                    property real fillW: pillFillRect.width

                                    property color fillColor: BatteryState.state === 1 ? Theme.color1 : Theme.color15
                                    property color emptyColor: Qt.hsva(fillColor.hsvHue, fillColor.hsvSaturation,
                                                                   fillColor.hsvValue * (BatteryState.state === 1 ? 0.50 : 0.40), 1)
                                    property color colorOnFill: (0.299*fillColor.r + 0.587*fillColor.g + 0.114*fillColor.b) > 0.5
                                                                  ? "#111111" : "#ffffff"
                                    property color colorOnEmpty: (0.299*emptyColor.r + 0.587*emptyColor.g + 0.114*emptyColor.b) > 0.5
                                                                  ? "#111111" : "#ffffff"

                                    // Zona izquierda (sobre el relleno)
                                    Item {
                                        clip: true; x: 0; y: 0
                                        width: splitZone.fillW; height: parent.height

                                        Image {
                                            x: (splitZone.width - 14) / 2
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 14; height: 14; sourceSize: Qt.size(14, 14)
                                            source: Theme.iconsPath + "bolt.svg"
                                            opacity: pillItem._isCharging && !pillItem.showHealth ? 1 : 0
                                            visible: opacity > 0
                                            Behavior on opacity {
                                                enabled: Theme.animationsEnabled
                                                NumberAnimation { duration: 300 }
                                            }
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: splitZone.colorOnFill
                                            }
                                        }

                                        Row {
                                            x: (splitZone.width - implicitWidth) / 2
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 2
                                            opacity: (pillItem.showHealth || !pillItem._isCharging) && BatteryState.healthPercentage > 0 ? 1 : 0
                                            visible: opacity > 0
                                            Behavior on opacity {
                                                enabled: Theme.animationsEnabled
                                                NumberAnimation { duration: 300 }
                                            }

                                            Image {
                                                width: 10; height: 10; sourceSize: Qt.size(10, 10)
                                                source: Theme.iconsPath + "battery_plus.svg"
                                                anchors.verticalCenter: parent.verticalCenter
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: splitZone.colorOnFill
                                                }
                                            }
                                            Text {
                                                text: Math.round(BatteryState.healthPercentage) + "%"
                                                color: splitZone.colorOnFill
                                                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                    }

                                    // Zona derecha (sobre el vacío)
                                    Item {
                                        clip: true
                                        x: splitZone.fillW; y: 0
                                        width: splitZone.width - splitZone.fillW; height: parent.height

                                        Image {
                                            x: (splitZone.width - 14) / 2 - parent.x
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 14; height: 14; sourceSize: Qt.size(14, 14)
                                            source: Theme.iconsPath + "bolt.svg"
                                            opacity: pillItem._isCharging && !pillItem.showHealth ? 1 : 0
                                            visible: opacity > 0
                                            Behavior on opacity {
                                                enabled: Theme.animationsEnabled
                                                NumberAnimation { duration: 300 }
                                            }
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: splitZone.colorOnEmpty
                                            }
                                        }

                                        Row {
                                            x: (splitZone.width - implicitWidth) / 2 - parent.x
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 2
                                            opacity: (pillItem.showHealth || !pillItem._isCharging) && BatteryState.healthPercentage > 0 ? 1 : 0
                                            visible: opacity > 0
                                            Behavior on opacity {
                                                enabled: Theme.animationsEnabled
                                                NumberAnimation { duration: 300 }
                                            }

                                            Image {
                                                width: 10; height: 10; sourceSize: Qt.size(10, 10)
                                                source: Theme.iconsPath + "battery_plus.svg"
                                                anchors.verticalCenter: parent.verticalCenter
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: splitZone.colorOnEmpty
                                                }
                                            }
                                            Text {
                                                text: Math.round(BatteryState.healthPercentage) + "%"
                                                color: splitZone.colorOnEmpty
                                                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        text: {
                            if (BatteryState.state === 1) {
                                var rateStr = BatteryState.changeRate > 0 ? " a " + Math.round(BatteryState.changeRate) + "W" : ""
                                var timeStr = BatteryState.estimatedSeconds > 0 ? " - " + formatSeconds(BatteryState.estimatedSeconds) + " " + I18n.t("applets.battery.to_full", "para completar") : ""
                                return I18n.t("applets.battery.charging", "Cargando") + rateStr + timeStr
                            } else if (BatteryState.state === 4) {
                                return I18n.t("applets.battery.full", "Completamente cargado")
                            } else {
                                var disRateStr = BatteryState.changeRate < 0 ? " (" + Math.abs(Math.round(BatteryState.changeRate)) + "W)" : ""
                                var disTimeStr = BatteryState.estimatedSeconds > 0 ? " - " + formatSeconds(BatteryState.estimatedSeconds) + " " + I18n.t("applets.battery.remaining", "restantes") : ""
                                return I18n.t("common.states.disconnected", "Desconectado") + disRateStr + disTimeStr
                            }
                        }
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 12 }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            // ── 2. SECCIÓN AJUSTES RÁPIDOS ──────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14

                    // ── BOTÓN WIFI ─────────────────────────────────────────
                    Rectangle {
                        id: wifiButton
                        Layout.fillWidth: true
                        height: 52
                        radius: 16
                        color: panelRoot.activeWifiColor
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
                        }

                        onXChanged: panelRoot.updateWifiGeom()
                        onYChanged: panelRoot.updateWifiGeom()
                        onWidthChanged: panelRoot.updateWifiGeom()
                        onHeightChanged: panelRoot.updateWifiGeom()

                        Component.onCompleted: panelRoot.updateWifiGeom()

                        RowLayout {
                            id: wifiButtonContent
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 8
                            spacing: 8
                            opacity: panelRoot.morphingCardElevated ? 0 : 1

                            MouseArea {
                                Layout.fillWidth: true
                                Layout.fillHeight: parent.height
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton

                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        panelRoot.openWifiMenu()
                                    } else {
                                        panelRoot.toggleWifiRadio()
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 8

                                    Image {
                                        width: 18; height: 18
                                        source: {
                                            if (WifiState.ethernetConnected) return Theme.iconsPath + "ethernet.svg"
                                            if (!WifiState.wifiEnabled || !WifiState.isConnected) return Theme.iconsPath + "wifi-off.svg"
                                            if (WifiState.signalLevel === 1) return Theme.iconsPath + "wifi-1.svg"
                                            if (WifiState.signalLevel === 2) return Theme.iconsPath + "wifi-2.svg"
                                            return Theme.iconsPath + "wifi-3.svg"
                                        }
                                        sourceSize: Qt.size(18, 18)
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : Theme.text
                                        }
                                    }

                                    Text {
                                        text: WifiState.wifiEnabled
                                            ? (WifiState.currentSsid !== "" ? WifiState.currentSsid : "WI-FI")
                                            : "WI-FI"
                                        color: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : Theme.text
                                        font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }
                            }

                            MouseArea {
                                width: 28; height: 28
                                Layout.alignment: Qt.AlignVCenter
                                cursorShape: Qt.PointingHandCursor
                                onClicked: panelRoot.openWifiMenu()

                                Image {
                                    anchors.centerIn: parent
                                    width: 16; height: 16
                                    source: Theme.iconsPath + "chevron-right.svg"
                                    sourceSize: Qt.size(16, 16)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : Theme.text
                                    }
                                }
                            }
                        }
                    }

                    // ── BOTÓN BLUETOOTH ─────────────────────────────────────
                    Rectangle {
                        id: btButton
                        Layout.fillWidth: true
                        height: 52
                        radius: 16
                        color: panelRoot.activeBtColor
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
                        }

                        onXChanged: panelRoot.updateBtGeom()
                        onYChanged: panelRoot.updateBtGeom()
                        onWidthChanged: panelRoot.updateBtGeom()
                        onHeightChanged: panelRoot.updateBtGeom()

                        Component.onCompleted: panelRoot.updateBtGeom()

                        RowLayout {
                            id: btButtonContent
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 8
                            spacing: 8
                            opacity: panelRoot.morphingBtCardElevated ? 0 : 1

                            MouseArea {
                                Layout.fillWidth: true
                                Layout.fillHeight: parent.height
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton

                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        panelRoot.openBtMenu()
                                    } else {
                                        if (panelRoot.btAdapter) {
                                            panelRoot.btAdapter.enabled = !panelRoot.btAdapter.enabled
                                        }
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 8

                                    Image {
                                        width: 18; height: 18
                                        source: Theme.iconsPath + (panelRoot.btEnabled ? "bluetooth-connected.svg" : "bluetooth-off.svg")
                                        sourceSize: Qt.size(18, 18)
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: panelRoot.btEnabled ? Theme.textOn(Theme.accent) : Theme.text
                                        }
                                    }

                                    Text {
                                        text: I18n.t("applets.bluetooth.title", "Bluetooth")
                                        color: panelRoot.btEnabled ? Theme.textOn(Theme.accent) : Theme.text
                                        font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }
                            }

                            MouseArea {
                                width: 28; height: 28
                                Layout.alignment: Qt.AlignVCenter
                                cursorShape: Qt.PointingHandCursor
                                onClicked: panelRoot.openBtMenu()

                                Image {
                                    anchors.centerIn: parent
                                    width: 16; height: 16
                                    source: Theme.iconsPath + "chevron-right.svg"
                                    sourceSize: Qt.size(16, 16)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: panelRoot.btEnabled ? Theme.textOn(Theme.accent) : Theme.text
                                    }
                                }
                            }
                        }
                    }
                }

                // ── FILA LUZ NOCTURNA Y GRABACIÓN ─────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14

                    // ── BOTÓN LUZ NOCTURNA ──────────────────────────────────
                    Rectangle {
                        id: nightlightButton
                        Layout.fillWidth: true
                        height: 52
                        radius: 16
                        color: panelRoot.nightlightActive ? Theme.accent : panelRoot.wifiOffColor
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: DisplaysState.toggleBlueLightFilter()

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 8

                                Image {
                                    width: 18; height: 18
                                    source: Theme.iconsPath + "weather/nightlight.svg"
                                    sourceSize: Qt.size(18, 18)
                                    rotation: panelRoot.nightlightActive ? -45 : 0
                                    Behavior on rotation {
                                        enabled: Theme.animationsEnabled
                                        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                                    }
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: panelRoot.nightlightActive ? Theme.textOn(Theme.accent) : Theme.text
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 1

                                    Text {
                                        text: I18n.t("applets.quicksettings.nightlight", "Luz nocturna")
                                        color: panelRoot.nightlightActive ? Theme.textOn(Theme.accent) : Theme.text
                                        font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        id: nightlightSubText
                                        text: panelRoot.nightlightSubtitle
                                        color: panelRoot.nightlightActive
                                            ? Qt.rgba(Theme.textOn(Theme.accent).r, Theme.textOn(Theme.accent).g, Theme.textOn(Theme.accent).b, 0.75)
                                            : Theme.muted
                                        font { family: Theme.fontFamily; pixelSize: 10; bold: false }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                        visible: opacity > 0
                                        opacity: text !== "" ? 1 : 0
                                        Behavior on opacity {
                                            enabled: Theme.animationsEnabled
                                            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── BOTÓN GRABACIÓN ─────────────────────────────────────
                    Rectangle {
                        id: recordingButton
                        Layout.fillWidth: true
                        height: 52
                        radius: 16
                        color: panelRoot.recordingActive ? Qt.rgba(0.92, 0.15, 0.15, 1.0) : panelRoot.wifiOffColor
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
                        }

                        Component.onCompleted: Qt.callLater(() => panelRoot.updateRecordingGeom())
                        onXChanged: panelRoot.updateRecordingGeom()
                        onYChanged: panelRoot.updateRecordingGeom()
                        onWidthChanged: panelRoot.updateRecordingGeom()

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 0
                            opacity: panelRoot.morphingRecordCardElevated ? 0 : 1

                            Item {
                                Layout.fillWidth: true
                                height: parent.height

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton

                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton) {
                                            panelRoot.openRecordingMenu()
                                        } else {
                                            if (panelRoot.recordingActive) {
                                                RecordingState.stop()
                                            } else {
                                                panelRoot.openRecordingMenu()
                                            }
                                        }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 4
                                        anchors.rightMargin: 4
                                        spacing: 8

                                        Image {
                                            width: 18; height: 18
                                            source: Theme.iconsPath + "screen-record.svg"
                                            sourceSize: Qt.size(18, 18)
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: panelRoot.recordingActive ? "#ffffff" : Theme.text
                                            }
                                        }

                                        Text {
                                            text: I18n.t("applets.quicksettings.recording", "Grabación")
                                            color: panelRoot.recordingActive ? "#ffffff" : Theme.text
                                            font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                width: 28; height: 28
                                Layout.alignment: Qt.AlignVCenter
                                cursorShape: Qt.PointingHandCursor
                                onClicked: panelRoot.openRecordingMenu()

                                Image {
                                    anchors.centerIn: parent
                                    width: 14; height: 14
                                    source: Theme.iconsPath + "chevron-right.svg"
                                    sourceSize: Qt.size(14, 14)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: panelRoot.recordingActive ? "#ffffff" : Theme.muted
                                    }
                                }
                            }
                        }
                    }
                }

                // ── FILA DE VOLUMEN CON SLIDER Y CHEVRON ───────────────────
                Rectangle {
                    Layout.fillWidth: true
                    height: 52
                    radius: 16
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                    border.width: 1
                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 10

                        // Botón Altavoz
                        Rectangle {
                            width: 38; height: 38
                            radius: 14
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

                            Image {
                                anchors.centerIn: parent
                                width: 18; height: 18
                                source: Theme.iconsPath + (panelRoot.volumeMuted ? "audio-volume-muted.svg" : (panelRoot.volumeLevel > 0.5 ? "audio-volume-high.svg" : "audio-volume-low.svg"))
                                sourceSize: Qt.size(18, 18)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Theme.accent
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (panelRoot.sink?.audio) {
                                        panelRoot.sink.audio.muted = !panelRoot.sink.audio.muted
                                    }
                                }
                            }
                        }

                        // Texto Porcentaje
                        Text {
                            text: Math.round((panelRoot.volumeLevel || 0) * 100) + "%"
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.65)
                            font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                            Layout.preferredWidth: 38
                        }

                        // Slider
                        Item {
                            id: volSliderTrack
                            Layout.fillWidth: true
                            height: 24

                            property real dragVol: 0.0
                            readonly property real vol: dragHandler.active ? dragVol : (panelRoot.volumeLevel || 0)

                            // Riel fondo
                            Rectangle {
                                x: 0
                                y: (parent.height - height) / 2
                                width: parent.width
                                height: 8
                                radius: 4
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)

                                // Riel progreso
                                Rectangle {
                                    width: Math.max(height, volSliderTrack.vol * parent.width)
                                    height: parent.height
                                    color: Theme.accent
                                    radius: 4
                                }
                            }

                            // Thumb
                            Rectangle {
                                id: thumb
                                x: volSliderTrack.vol * (volSliderTrack.width - width)
                                y: (parent.height - height) / 2
                                width: 10
                                height: 24
                                radius: 5
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1.0, Theme.accent.hsvValue + 0.15), 0.95)

                                DragHandler {
                                    id: dragHandler
                                    target: null
                                    xAxis.enabled: true
                                    yAxis.enabled: false
                                    onActiveChanged: {
                                        if (active) {
                                            volSliderTrack.dragVol = AudioConfig.clampVolume(panelRoot.volumeLevel || 0);
                                        }
                                    }
                                    onCentroidChanged: {
                                        if (active && panelRoot.sink?.audio) {
                                            var localX = volSliderTrack.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x;
                                            var rawVol = localX / volSliderTrack.width;
                                            var steppedVol = AudioConfig.clampVolume(rawVol);
                                            if (volSliderTrack.dragVol !== steppedVol) {
                                                volSliderTrack.dragVol = steppedVol;
                                                if (AudioConfig.unmuteOnVolumeChange && steppedVol > 0 && panelRoot.sink.audio.muted)
                                                    panelRoot.sink.audio.muted = false;
                                                if (panelRoot.sink.audio.volume !== steppedVol)
                                                    panelRoot.sink.audio.volume = steppedVol;
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.NoButton
                                    cursorShape: Qt.SizeHorCursor
                                }
                            }

                            // Clic directo en el riel
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    if (panelRoot.sink?.audio) {
                                        var steppedVol = AudioConfig.clampVolume(mouse.x / volSliderTrack.width);
                                        if (AudioConfig.unmuteOnVolumeChange && steppedVol > 0 && panelRoot.sink.audio.muted)
                                            panelRoot.sink.audio.muted = false;
                                        panelRoot.sink.audio.volume = steppedVol;
                                    }
                                }
                            }
                        }

                        // Botón Chevron Mixer / Audio Submenu
                        Rectangle {
                            id: volChevronBtn
                            width: 38; height: 38
                            radius: 14
                            clip: true
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

                            Component.onCompleted: Qt.callLater(() => panelRoot.updateVolGeom())
                            onXChanged: panelRoot.updateVolGeom()
                            onYChanged: panelRoot.updateVolGeom()
                            onWidthChanged: panelRoot.updateVolGeom()

                            Image {
                                id: volChevronIcon
                                anchors.centerIn: parent
                                width: 16; height: 16
                                source: Theme.iconsPath + "chevron-right.svg"
                                sourceSize: Qt.size(16, 16)
                                opacity: panelRoot.morphingVolCardElevated ? 0 : 1
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Theme.accent
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: panelRoot.openVolMenu()
                            }
                        }
                    }
                }
            }
        }

            // Placeholder para calcular geometría dinámica del submenú de Privacidad
            Item {
                id: privacySpacePlaceholder
                Layout.fillWidth: true
                visible: panelRoot.privacyMenuOpen
                implicitHeight: visible ? panelRoot.privacyGeom.height : 0
            }

            // ── 3. SECCIÓN NOTIFICACIONES (Importado directamente de NotificationApplet.qml) ──
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                // Encabezado Notificaciones [Notificaciones] [DND] [Limpiar]
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    spacing: 8

                    Image {
                        width: 18; height: 18
                        source: Theme.iconsPath + (NotificationStore.doNotDisturb ? "notifications-off.svg" : "notifications.svg")
                        sourceSize: Qt.size(18, 18)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: NotificationStore.doNotDisturb ? Theme.muted : Theme.text
                        }
                    }

                    Text {
                        text: I18n.t("applets.notifications.title")
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                        Layout.fillWidth: true
                    }

                    // Switch DND
                    RowLayout {
                        spacing: 5
                        Layout.alignment: Qt.AlignVCenter

                        Text {
                            text: I18n.t("applets.notifications.dnd")
                            color: NotificationStore.doNotDisturb ? Theme.success : Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                ColorAnimation { duration: 200 }
                            }
                        }

                        Rectangle {
                            width: 34; height: 18; radius: 9
                            color: NotificationStore.doNotDisturb
                                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.85)
                                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                ColorAnimation { duration: 200 }
                            }

                            Rectangle {
                                width: 12; height: 12; radius: 6
                                color: Theme.text
                                anchors.verticalCenter: parent.verticalCenter
                                x: NotificationStore.doNotDisturb ? parent.width - width - 3 : 3
                                Behavior on x {
                                    enabled: Theme.animationsEnabled
                                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NotificationStore.doNotDisturb = !NotificationStore.doNotDisturb
                            }
                        }
                    }

                    // Botón Limpiar (con animaciones de flash y stagger)
                    Rectangle {
                        visible: NotificationStore.model.count > 0
                        height: 22
                        width: clearLabel.implicitWidth + 16
                        radius: 8
                        scale: clearMa.pressed ? 0.94 : 1
                        Behavior on scale {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                        }
                        color: clearMa.pressed
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                            : clearHov.containsMouse
                              ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                              : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 80 }
                        }

                        Rectangle {
                            id: clearFlash
                            anchors.fill: parent; radius: 8
                            color: Theme.accent; opacity: 0
                        }
                        SequentialAnimation {
                            id: clearFlashAnim
                            NumberAnimation { target: clearFlash; property: "opacity"; to: 0.30; duration: 60 }
                            NumberAnimation { target: clearFlash; property: "opacity"; to: 0; duration: 180 }
                        }

                        Text {
                            id: clearLabel
                            anchors.centerIn: parent
                            text: I18n.t("common.actions.clear")
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                        }
                        HoverHandler { id: clearHov }
                        MouseArea {
                            id: clearMa
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                clearFlashAnim.restart()
                                if (!panelRoot.clearingAll) {
                                    panelRoot.clearingAll = true
                                    clearAllTimer.start()
                                }
                            }
                        }

                        Timer {
                            id: clearAllTimer
                            interval: 220 + Math.min(NotificationStore.model.count, 8) * 50 + 60
                            onTriggered: {
                                NotificationStore.clearAll()
                                panelRoot.clearingAll = false
                            }
                        }
                    }
                }

                // ── ÁREA DE LISTA DE NOTIFICACIONES ───────────────────────────
                ClippingRectangle {
                    id: listArea
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 16
                    color: "transparent"

                    // ESTADO VACÍO
                    Column {
                        anchors.centerIn: parent
                        visible: NotificationStore.model.count === 0
                        spacing: 7
                        Image {
                            width: 28; height: 28
                            anchors.horizontalCenter: parent.horizontalCenter
                            source: Theme.iconsPath + "notifications.svg"
                            sourceSize: Qt.size(28, 28)
                            opacity: 0.22
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.text
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: I18n.t("applets.notifications.empty")
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 12 }
                        }
                    }

                    // LISTA CON SWIPE TO DISMISS
                    ListView {
                        id: notifListView
                        anchors.fill: parent
                        visible: NotificationStore.model.count > 0
                        model: NotificationStore.model
                        spacing: 6
                        clip: true
                        readonly property bool _sbVis: !GeneralConfig.hideScrollbars && (typeof notifSb !== "undefined" && notifSb.size < 1.0)
                        readonly property int firstVisibleIndex: indexAt(2, contentY + 2)

                        ScrollBar.vertical: ScrollBar {
                            id: notifSb
                            policy: GeneralConfig.hideScrollbars ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded
                            visible: !GeneralConfig.hideScrollbars && (size < 1.0)
                            width: 4
                            anchors.right: parent.right
                            anchors.rightMargin: 16
                            contentItem: Rectangle {
                                implicitWidth: 4
                                radius: 2
                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.4)
                            }
                        }

                        add: Transition {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 250 }
                        }
                        remove: Transition {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { property: "opacity"; to: 0; duration: 250 }
                        }
                        addDisplaced: Transition {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { property: "y"; duration: 250; easing.type: Easing.OutCubic }
                        }
                        removeDisplaced: Transition {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { property: "y"; duration: 250; easing.type: Easing.OutCubic }
                        }

                        // DELEGATE DE TARJETA CON SWIPE / ARRASTRE
                        delegate: Rectangle {
                            id: notifDel
                            transform: Translate { x: baseCenter + dragX + adjX }

                            property real baseCenter: 16
                            property real dragX: 0
                            property real adjX: {
                                if (panelRoot.draggingListIndex === -1) return 0
                                if (panelRoot.draggingNid === notifDel.itemId) return 0
                                var dist = Math.abs(notifDel.listIndex - panelRoot.draggingListIndex)
                                var factor = dist === 1 ? 0.35 : 0.0
                                var offset = panelRoot.draggingOffset * factor
                                var limit = notifDel.width / 8
                                if (offset > limit) offset = limit
                                if (offset < -limit) offset = -limit
                                return offset
                            }

                            Behavior on adjX {
                                enabled: Theme.animationsEnabled
                                SpringAnimation { spring: 4.5; damping: 0.40; epsilon: 0.25 }
                            }
                            Behavior on dragX {
                                enabled: Theme.animationsEnabled && (typeof dragHandler !== "undefined" && !dragHandler.active)
                                SpringAnimation { spring: 5.0; damping: 0.42; epsilon: 0.25 }
                            }

                            property int    itemId:        (typeof notifId !== "undefined") ? notifId : ((model && model.notifId !== undefined) ? model.notifId : -1)
                            onItemIdChanged: {
                                if (typeof notifDel !== "undefined") {
                                    notifDel.dragX = 0
                                }
                            }
                            property bool   clearAnimMode: false
                            property int    listIndex:     index
                            readonly property int animIndex: listIndex - (ListView.view.firstVisibleIndex >= 0 ? ListView.view.firstVisibleIndex : 0)
                            property string itemSummary:   (typeof summary !== "undefined") ? summary : ((model && model.summary) || "")
                            property string itemBody:      (typeof bodyPlain !== "undefined") ? bodyPlain : ((model && model.bodyPlain) || "")
                            property string itemAppName:   (typeof appName !== "undefined") ? appName : ((model && model.appName) || "")
                            property string itemAppIcon:   (typeof appIcon !== "undefined") ? appIcon : ((model && model.appIcon) || "")
                            property string itemTimestamp: (typeof timestamp !== "undefined") ? timestamp : ((model && model.timestamp) || "")
                            property int    itemUrgency:   (typeof urgency !== "undefined") ? urgency : ((model && model.urgency !== undefined) ? model.urgency : 1)
                            property string itemDefId:     (typeof defaultIdentifier !== "undefined") ? defaultIdentifier : ((model && model.defaultIdentifier) || "")
                            property var    itemBtns:      {
                                var rawBtns = (typeof actionButtons !== "undefined") ? actionButtons : (model ? model.actionButtons : null)
                                if (!rawBtns) return [];
                                try { return JSON.parse(rawBtns || "[]") } catch(e) { return [] }
                            }
                            property string itemImgSrc:    (model && model.imgSrc) || ""
                            property int    itemProgress:  (model && model.progressValue !== undefined) ? model.progressValue : -1

                            width:  ListView.view.width - 32 - (ListView.view._sbVis ? 8 : 0)
                            height: notifItemCol.implicitHeight + 16

                            radius: 10
                            color: Qt.rgba(
                                BarStyleConfig.appletBgColor.r,
                                BarStyleConfig.appletBgColor.g,
                                BarStyleConfig.appletBgColor.b,
                                Math.min(1.0, BarStyleConfig.effectiveAppletOpacity + 0.10))

                            border.color: itemUrgency === 2
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.7)
                                : "transparent"
                            border.width: itemUrgency === 2 ? 1 : 0

                            DragHandler {
                                id: dragHandler
                                target: null
                                xAxis.enabled: true
                                yAxis.enabled: false

                                onTranslationChanged: {
                                    var tx = translation.x
                                    var maxDrag = notifDel.width * 1.15
                                    if (tx > maxDrag) tx = maxDrag
                                    if (tx < -maxDrag) tx = -maxDrag

                                    notifDel.dragX = tx
                                    panelRoot.draggingOffset = tx
                                }

                                onActiveChanged: {
                                    if (active) {
                                        panelRoot.draggingNid = notifDel.itemId
                                    } else {
                                        panelRoot.draggingNid = -1
                                        panelRoot.draggingOffset = 0

                                        if (Math.abs(notifDel.dragX) > notifDel.width / 8) {
                                            var dir = notifDel.dragX > 0 ? 1 : -1
                                            dismissSwipeAnim.to = dir * notifDel.width
                                            dismissSwipeAnim.restart()
                                        } else {
                                            notifDel.dragX = 0
                                        }
                                    }
                                }
                            }

                            NumberAnimation {
                                id: dismissSwipeAnim
                                target: notifDel
                                property: "dragX"
                                duration: 220
                                easing.type: Easing.OutCubic
                                onFinished: {
                                    if (!notifDel.clearAnimMode) {
                                        var nidToDismiss = (model && model.notifId !== undefined) ? model.notifId : notifDel.itemId
                                        NotificationStore.dismissNotif(nidToDismiss)
                                    }
                                }
                            }

                            Connections {
                                target: panelRoot
                                function onClearingAllChanged() {
                                    if (panelRoot.clearingAll) clearStaggerTimer.start()
                                }
                            }
                            Timer {
                                id: clearStaggerTimer
                                interval: Math.max(0, notifDel.animIndex) * 50
                                onTriggered: {
                                    notifDel.clearAnimMode = true
                                    dismissSwipeAnim.to = notifDel.width
                                    dismissSwipeAnim.restart()
                                }
                            }

                            Column {
                                id: notifItemCol
                                opacity: Math.max(0, 1 - (Math.abs(notifDel.dragX) / notifDel.width))
                                anchors {
                                    left:  parent.left;  leftMargin:  10
                                    right: parent.right; rightMargin: 10
                                    top:   parent.top;   topMargin:   8
                                }
                                spacing: 5

                                RowLayout {
                                    width:   parent.width
                                    spacing: 5

                                    Item {
                                        readonly property bool bothPresent: notifDel.itemImgSrc !== "" && notifDel.itemAppIcon !== ""
                                        Layout.preferredWidth:  bothPresent ? 30 : 22
                                        Layout.preferredHeight: bothPresent ? 30 : 22
                                        Layout.alignment: Qt.AlignVCenter
                                        visible: notifDel.itemImgSrc !== "" || notifDel.itemAppIcon !== ""

                                        ClippingRectangle {
                                            width: 22; height: 22
                                            x: 0; y: 0
                                            radius: 6; color: "transparent"
                                            Image {
                                                anchors.fill: parent
                                                source: {
                                                    var s = notifDel.itemImgSrc
                                                    if (s !== "") {
                                                        if (s.startsWith("/")) return "file://" + s
                                                        return s
                                                    }
                                                    var ic = notifDel.itemAppIcon
                                                    if (!ic || ic === "") return ""
                                                    return NotificationStore.resolveIconUrl(ic)
                                                }
                                                sourceSize: Qt.size(22, 22)
                                                fillMode: Image.PreserveAspectCrop
                                                smooth: true
                                            }
                                        }

                                        Rectangle {
                                            visible: parent.bothPresent
                                            width: 16; height: 16
                                            anchors.right:  parent.right
                                            anchors.bottom: parent.bottom
                                            radius: 4; clip: true
                                            color: Theme.surface
                                            border.color: Qt.rgba(0, 0, 0, 0.35)
                                            border.width: 1
                                            Image {
                                                anchors.fill: parent
                                                anchors.margins: 1
                                                source: {
                                                    var ic = notifDel.itemAppIcon
                                                    if (!ic || ic === "") return ""
                                                    return NotificationStore.resolveIconUrl(ic)
                                                }
                                                sourceSize: Qt.size(16, 16)
                                                fillMode: Image.PreserveAspectFit
                                                smooth: true
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text:  notifDel.itemAppName
                                        color: Theme.text
                                        font { family: Theme.fontFamily; pixelSize: 12 }
                                        elide: Text.ElideRight
                                    }

                                    // Badge de Urgencia / Prioridad (baja, crítica) estilo botón sin borde
                                    Rectangle {
                                        visible: notifDel.itemUrgency === 2 || notifDel.itemUrgency === 0
                                        height: 18
                                        width:  urgText.implicitWidth + 12
                                        radius: 6

                                        color: notifDel.itemUrgency === 2
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                            : (notifDel.itemUrgency === 1
                                                ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                                                : Qt.rgba(Theme.muted.r, Theme.muted.g, Theme.muted.b, 0.15))

                                        border.color: notifDel.itemUrgency === 2
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.50)
                                            : (notifDel.itemUrgency === 1
                                                ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.25)
                                                : Qt.rgba(Theme.muted.r, Theme.muted.g, Theme.muted.b, 0.30))
                                        border.width: 1

                                        Text {
                                            id: urgText
                                            anchors.centerIn: parent
                                            text: notifDel.itemUrgency === 2
                                                ? I18n.t("applets.notifications.urgent")
                                                : (notifDel.itemUrgency === 1
                                                    ? I18n.t("osd.urgency_normal")
                                                    : I18n.t("osd.urgency_low"))
                                            color: notifDel.itemUrgency === 2
                                                ? Theme.accent
                                                : (notifDel.itemUrgency === 1 ? Theme.text : Theme.muted)
                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                        }
                                    }

                                    Text {
                                        text:    notifDel.itemTimestamp
                                        color:   Theme.text
                                        opacity: 0.65
                                        font { family: Theme.fontFamily; pixelSize: 10 }
                                    }

                                    Item {
                                        width: 18; height: 18
                                        Text {
                                            anchors.centerIn: parent
                                            text: "×"; font.pixelSize: 16
                                            font.family: Theme.fontFamily
                                            color: xHov.containsMouse ? Theme.text : Theme.muted
                                            Behavior on color {
                                                enabled: Theme.animationsEnabled
                                                ColorAnimation { duration: 80 }
                                            }
                                        }
                                        HoverHandler { id: xHov }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                var nidToDismiss = (model && model.notifId !== undefined) ? model.notifId : notifDel.itemId
                                                NotificationStore.dismissNotif(nidToDismiss)
                                            }
                                        }
                                    }
                                }

                                Text {
                                    width:   parent.width
                                    visible: notifDel.itemSummary !== ""
                                    text:    notifDel.itemSummary
                                    color:   Theme.text
                                    font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide:   Text.ElideRight
                                }

                                Text {
                                    width:   parent.width
                                    visible: notifDel.itemBody !== ""
                                    text:    notifDel.itemBody
                                    color:   Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.72)
                                    font { family: Theme.fontFamily; pixelSize: 11 }
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 3
                                    elide:   Text.ElideRight
                                }

                                RowLayout {
                                    visible: notifDel.itemProgress >= 0
                                    width:   parent.width
                                    height:  14
                                    spacing: 6
                                    Item {
                                        Layout.fillWidth: true
                                        height: 6
                                        Layout.alignment: Qt.AlignVCenter
                                        Rectangle {
                                            anchors.fill: parent; radius: 3
                                            color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                                            Rectangle {
                                                width: parent.width * Math.max(0, Math.min(100, notifDel.itemProgress)) / 100
                                                height: parent.height; radius: parent.radius
                                                gradient: Gradient {
                                                    orientation: Gradient.Horizontal
                                                    GradientStop { position: 0.0; color: Theme.accent }
                                                    GradientStop { position: 1.0; color: Theme.success }
                                                }
                                                Behavior on width {
                                                    enabled: Theme.animationsEnabled
                                                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                                                }
                                            }
                                        }
                                    }
                                    Text {
                                        text:  notifDel.itemProgress + "%"
                                        color: Theme.success
                                        Layout.alignment: Qt.AlignVCenter
                                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                    }
                                }

                                Flow {
                                    width:   parent.width
                                    spacing: 5
                                    visible: notifDel.itemBtns.length > 0 || notifDel.itemDefId !== ""

                                    Rectangle {
                                        visible: notifDel.itemDefId !== ""
                                        height:  24
                                        width:   openLabel.implicitWidth + 18
                                        radius:  8
                                        scale: openMa.pressed ? 0.94 : 1.0
                                        Behavior on scale {
                                            enabled: Theme.animationsEnabled
                                            NumberAnimation { duration: 250; easing.type: Easing.OutBack }
                                        }
                                        color: openMa.pressed
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
                                            : openHov.containsMouse
                                              ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                              : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                            ColorAnimation { duration: 100 }
                                        }
                                        Rectangle { id: openFlash; anchors.fill: parent; radius: 8; color: Theme.accent; opacity: 0 }
                                        SequentialAnimation {
                                            id: openFlashAnim
                                            NumberAnimation { target: openFlash; property: "opacity"; to: 0.35; duration: 60 }
                                            NumberAnimation { target: openFlash; property: "opacity"; to: 0; duration: 200 }
                                        }
                                        Text {
                                            id: openLabel; anchors.centerIn: parent
                                            text: I18n.t("common.actions.open"); color: Theme.accent
                                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                        }
                                        HoverHandler { id: openHov }
                                        MouseArea {
                                            id: openMa
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (Theme.animationsEnabled) openFlashAnim.restart()
                                                NotificationStore.invokeAction(notifDel.itemId, notifDel.itemDefId)
                                            }
                                        }
                                    }

                                    Repeater {
                                        model: notifDel.itemBtns
                                        delegate: Rectangle {
                                            height:  24
                                            width:   extraLabel.implicitWidth + 18
                                            radius:  8
                                            scale: extraMa.pressed ? 0.94 : 1.0
                                            Behavior on scale {
                                                enabled: Theme.animationsEnabled
                                                NumberAnimation { duration: 250; easing.type: Easing.OutBack }
                                            }
                                            color: extraMa.pressed
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
                                                : extraHov.containsMouse
                                                  ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                                  : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                                            Behavior on color {
                                                enabled: Theme.animationsEnabled
                                                ColorAnimation { duration: 100 }
                                            }
                                            Rectangle { id: extraFlash; anchors.fill: parent; radius: 8; color: Theme.accent; opacity: 0 }
                                            SequentialAnimation {
                                                id: extraFlashAnim
                                                NumberAnimation { target: extraFlash; property: "opacity"; to: 0.35; duration: 60 }
                                                NumberAnimation { target: extraFlash; property: "opacity"; to: 0; duration: 200 }
                                            }
                                            Text {
                                                id: extraLabel; anchors.centerIn: parent
                                                text:  modelData.text || ""
                                                color: Theme.accent
                                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                            }
                                            HoverHandler { id: extraHov }
                                            MouseArea {
                                                id: extraMa
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (Theme.animationsEnabled) extraFlashAnim.restart()
                                                    NotificationStore.invokeAction(
                                                        notifDel.itemId, modelData.identifier)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MORPHING WIFI MENU CONTAINER
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: morphingWifiCard
        z: panelRoot.morphingCardElevated ? 15 : 5

        x: (openWifiMenuAnim.running || closeWifiMenuAnim.running) ? morphingWifiCard.x : (panelRoot.wifiMenuOpen ? 16 : (panelRoot.wifiButtonGeom.x + mainContentLayer.x))
        y: (openWifiMenuAnim.running || closeWifiMenuAnim.running) ? morphingWifiCard.y : (panelRoot.wifiMenuOpen ? 16 : panelRoot.wifiButtonGeom.y)
        width: (openWifiMenuAnim.running || closeWifiMenuAnim.running) ? morphingWifiCard.width : (panelRoot.wifiMenuOpen ? Math.max(300, panelRoot.width - 32) : panelRoot.wifiButtonGeom.width)
        height: (openWifiMenuAnim.running || closeWifiMenuAnim.running) ? morphingWifiCard.height : (panelRoot.wifiMenuOpen ? Math.max(400, panelRoot.height - 32) : panelRoot.wifiButtonGeom.height)
        radius: (openWifiMenuAnim.running || closeWifiMenuAnim.running) ? morphingWifiCard.radius : (panelRoot.wifiMenuOpen ? 22 : 16)
        color: panelRoot.activeWifiColor
        Behavior on color {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
        }

        property color contentTextColor: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : Theme.text
        Behavior on contentTextColor {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 200 }
        }

        clip: true
        opacity: panelRoot.morphingCardElevated ? 1 : 0
        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }
        visible: panelRoot.morphingCardElevated || openWifiMenuAnim.running || closeWifiMenuAnim.running

        RowLayout {
            id: wifiCardBtnContent
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 52
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 8
            z: 10

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: parent.height

                RowLayout {
                    anchors.fill: parent
                    spacing: 8

                    Image {
                        width: 18; height: 18
                        source: {
                            if (WifiState.ethernetConnected) return Theme.iconsPath + "ethernet.svg"
                            if (!WifiState.wifiEnabled || !WifiState.isConnected) return Theme.iconsPath + "wifi-off.svg"
                            if (WifiState.signalLevel === 1) return Theme.iconsPath + "wifi-1.svg"
                            if (WifiState.signalLevel === 2) return Theme.iconsPath + "wifi-2.svg"
                            return Theme.iconsPath + "wifi-3.svg"
                        }
                        sourceSize: Qt.size(18, 18)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : Theme.text
                        }
                    }

                    Text {
                        text: WifiState.wifiEnabled
                            ? (WifiState.currentSsid !== "" ? WifiState.currentSsid : "WI-FI")
                            : "WI-FI"
                        color: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            Item {
                width: 28; height: 28
                Layout.alignment: Qt.AlignVCenter

                Image {
                    anchors.centerIn: parent
                    width: 16; height: 16
                    source: Theme.iconsPath + "chevron-right.svg"
                    sourceSize: Qt.size(16, 16)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : Theme.text
                    }
                }
            }
        }

        // ─────────────────────────────────────────────────────────────────────
        // VISTA DETALLADA DEL MENÚ WIFI (Importado de submenus/WifiSubmenu.qml)
        // ─────────────────────────────────────────────────────────────────────
        WifiSubmenu {
            id: wifiDetailView
            z: 20
            anchors.fill: parent
            anchors.margins: 16
            opacity: 0
            visible: false
            panelRoot: panelRoot
            morphingCard: morphingWifiCard
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MORPHING BLUETOOTH MENU CONTAINER
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: morphingBtCard
        z: panelRoot.morphingBtCardElevated ? 15 : 5

        x: (openBtMenuAnim.running || closeBtMenuAnim.running) ? morphingBtCard.x : (panelRoot.btMenuOpen ? 16 : (panelRoot.btButtonGeom.x + mainContentLayer.x))
        y: (openBtMenuAnim.running || closeBtMenuAnim.running) ? morphingBtCard.y : (panelRoot.btMenuOpen ? 16 : panelRoot.btButtonGeom.y)
        width: (openBtMenuAnim.running || closeBtMenuAnim.running) ? morphingBtCard.width : (panelRoot.btMenuOpen ? Math.max(300, panelRoot.width - 32) : panelRoot.btButtonGeom.width)
        height: (openBtMenuAnim.running || closeBtMenuAnim.running) ? morphingBtCard.height : (panelRoot.btMenuOpen ? Math.max(400, panelRoot.height - 32) : panelRoot.btButtonGeom.height)
        radius: (openBtMenuAnim.running || closeBtMenuAnim.running) ? morphingBtCard.radius : (panelRoot.btMenuOpen ? 22 : 16)
        color: panelRoot.activeBtColor
        Behavior on color {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
        }

        property color contentTextColor: panelRoot.btEnabled ? Theme.textOn(Theme.accent) : Theme.text
        Behavior on contentTextColor {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 200 }
        }

        clip: true
        opacity: panelRoot.morphingBtCardElevated ? 1 : 0
        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }
        visible: panelRoot.morphingBtCardElevated || openBtMenuAnim.running || closeBtMenuAnim.running

        RowLayout {
            id: btCardBtnContent
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 52
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 8
            z: 10

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: parent.height

                RowLayout {
                    anchors.fill: parent
                    spacing: 8

                    Image {
                        width: 18; height: 18
                        source: Theme.iconsPath + (panelRoot.btEnabled ? "bluetooth-connected.svg" : "bluetooth-off.svg")
                        sourceSize: Qt.size(18, 18)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: panelRoot.btEnabled ? Theme.textOn(Theme.accent) : Theme.text
                        }
                    }

                    Text {
                        text: I18n.t("applets.bluetooth.title", "Bluetooth")
                        color: panelRoot.btEnabled ? Theme.textOn(Theme.accent) : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            Item {
                width: 28; height: 28
                Layout.alignment: Qt.AlignVCenter

                Image {
                    anchors.centerIn: parent
                    width: 16; height: 16
                    source: Theme.iconsPath + "chevron-right.svg"
                    sourceSize: Qt.size(16, 16)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: panelRoot.btEnabled ? Theme.textOn(Theme.accent) : Theme.text
                    }
                }
            }
        }

        BluetoothSubmenu {
            id: btDetailView
            z: 20
            anchors.fill: parent
            anchors.margins: 16
            opacity: 0
            visible: false
            panelRoot: panelRoot
            morphingCard: morphingBtCard
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MORPHING AUDIO MENU CONTAINER
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: morphingVolCard
        z: panelRoot.morphingVolCardElevated ? 15 : 5

        x: (openVolMenuAnim.running || closeVolMenuAnim.running) ? morphingVolCard.x : (panelRoot.volMenuOpen ? 16 : (panelRoot.volButtonGeom.x + mainContentLayer.x))
        y: (openVolMenuAnim.running || closeVolMenuAnim.running) ? morphingVolCard.y : (panelRoot.volMenuOpen ? 16 : panelRoot.volButtonGeom.y)
        width: (openVolMenuAnim.running || closeVolMenuAnim.running) ? morphingVolCard.width : (panelRoot.volMenuOpen ? Math.max(300, panelRoot.width - 32) : panelRoot.volButtonGeom.width)
        height: (openVolMenuAnim.running || closeVolMenuAnim.running) ? morphingVolCard.height : (panelRoot.volMenuOpen ? Math.max(400, panelRoot.height - 32) : panelRoot.volButtonGeom.height)
        radius: (openVolMenuAnim.running || closeVolMenuAnim.running) ? morphingVolCard.radius : (panelRoot.volMenuOpen ? 22 : 14)
        color: panelRoot.volMenuOpen ? panelRoot.activeVolColor : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
        Behavior on color {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
        }

        property color contentTextColor: Theme.accent
        Behavior on contentTextColor {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 200 }
        }

        clip: true
        opacity: panelRoot.morphingVolCardElevated ? 1 : 0
        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }
        visible: panelRoot.morphingVolCardElevated || openVolMenuAnim.running || closeVolMenuAnim.running

        Item {
            id: volCardBtnContent
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 38
            z: 10

            Image {
                anchors.centerIn: parent
                width: 16; height: 16
                source: Theme.iconsPath + "chevron-right.svg"
                sourceSize: Qt.size(16, 16)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.accent
                }
            }
        }

        AudioSubmenu {
            id: volDetailView
            z: 20
            anchors.fill: parent
            anchors.margins: 16
            opacity: 0
            visible: false
            panelRoot: panelRoot
            morphingCard: morphingVolCard
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MORPHING PRIVACY MENU CONTAINER
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: morphingPrivacyCard
        z: panelRoot.morphingPrivacyCardElevated ? 15 : 5

        x: (openPrivacyMenuAnim.running || closePrivacyMenuAnim.running) ? morphingPrivacyCard.x : (panelRoot.privacyMenuOpen ? 16 : (panelRoot.width - 40 + mainContentLayer.x))
        y: (openPrivacyMenuAnim.running || closePrivacyMenuAnim.running) ? morphingPrivacyCard.y : (panelRoot.privacyMenuOpen ? 16 : 16)
        width: (openPrivacyMenuAnim.running || closePrivacyMenuAnim.running) ? morphingPrivacyCard.width : (panelRoot.privacyMenuOpen ? (panelRoot.width - 32) : 24)
        height: (openPrivacyMenuAnim.running || closePrivacyMenuAnim.running) ? morphingPrivacyCard.height : (panelRoot.privacyMenuOpen ? panelRoot.privacyGeom.height : 24)
        radius: (openPrivacyMenuAnim.running || closePrivacyMenuAnim.running) ? morphingPrivacyCard.radius : (panelRoot.privacyMenuOpen ? 20 : 12)

        Behavior on height {
            enabled: Theme.animationsEnabled && panelRoot.privacyMenuOpen && !openPrivacyMenuAnim.running && !closePrivacyMenuAnim.running
            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
        }

        color: PrivacyState.sshActive ? "#FF8C00" : "#3DDC84"
        Behavior on color {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
        }

        clip: true
        opacity: panelRoot.morphingPrivacyCardElevated ? 1 : 0
        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }
        visible: panelRoot.morphingPrivacyCardElevated || openPrivacyMenuAnim.running || closePrivacyMenuAnim.running

        MouseArea {
            anchors.fill: parent
            onClicked: (mouse) => { mouse.accepted = true }
        }

        PrivacySubmenu {
            id: privacyDetailView
            z: 20
            anchors.fill: parent
            opacity: 0
            visible: false
            panelRoot: panelRoot
            morphingCard: morphingPrivacyCard
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MORPHING RECORDING MENU CONTAINER
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: morphingRecordCard
        z: panelRoot.morphingRecordCardElevated ? 15 : 5

        x: (openRecordingMenuAnim.running || closeRecordingMenuAnim.running) ? morphingRecordCard.x : (panelRoot.recordingMenuOpen ? 16 : (panelRoot.recordingButtonGeom.x + mainContentLayer.x))
        y: (openRecordingMenuAnim.running || closeRecordingMenuAnim.running) ? morphingRecordCard.y : (panelRoot.recordingMenuOpen ? 16 : (panelRoot.recordingButtonGeom.y + mainContentLayer.y))
        width: (openRecordingMenuAnim.running || closeRecordingMenuAnim.running) ? morphingRecordCard.width : (panelRoot.recordingMenuOpen ? (panelRoot.width - 32) : panelRoot.recordingButtonGeom.width)
        height: (openRecordingMenuAnim.running || closeRecordingMenuAnim.running) ? morphingRecordCard.height : (panelRoot.recordingMenuOpen ? panelRoot.topSectionHeight : panelRoot.recordingButtonGeom.height)
        radius: (openRecordingMenuAnim.running || closeRecordingMenuAnim.running) ? morphingRecordCard.radius : (panelRoot.recordingMenuOpen ? 20 : 16)

        color: RecordingState.recording ? Qt.rgba(0.92, 0.15, 0.15, 1.0) : panelRoot.wifiOffColor
        Behavior on color {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
        }

        clip: true
        opacity: panelRoot.morphingRecordCardElevated ? 1 : 0
        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }
        visible: (panelRoot.morphingRecordCardElevated || openRecordingMenuAnim.running || closeRecordingMenuAnim.running) && panelRoot.activePage === 0

        MouseArea {
            anchors.fill: parent
            onClicked: (mouse) => { mouse.accepted = true }
        }

        RowLayout {
            id: recordingCardBtnContent
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 52
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 8
            z: 10

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: parent.height

                RowLayout {
                    anchors.fill: parent
                    spacing: 8

                    Image {
                        width: 18; height: 18
                        source: Theme.iconsPath + "screen-record.svg"
                        sourceSize: Qt.size(18, 18)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: panelRoot.recordingActive ? "#ffffff" : Theme.text
                        }
                    }

                    Text {
                        text: I18n.t("applets.quicksettings.recording", "Grabación")
                        color: panelRoot.recordingActive ? "#ffffff" : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            Item {
                width: 28; height: 28
                Layout.alignment: Qt.AlignVCenter

                Image {
                    anchors.centerIn: parent
                    width: 14; height: 14
                    source: Theme.iconsPath + "chevron-right.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: panelRoot.recordingActive ? "#ffffff" : Theme.muted
                    }
                }
            }
        }

        RecordingSubmenu {
            id: recordingDetailView
            z: 20
            anchors.fill: parent
            opacity: 0
            visible: false
            panelRoot: panelRoot
            morphingCard: morphingRecordCard
        }
    }

    // Helper formato de segundos a string
    function formatSeconds(secs) {
        if (!secs || secs <= 0) return ""
        var m = Math.floor(secs / 60)
        var h = Math.floor(m / 60)
        m = m % 60
        if (h > 0) return h + "h " + m + "m"
        return m + " min"
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CAPA PÁGINA 2: RELOJ Y CALENDARIO (Maqueta)
    // ─────────────────────────────────────────────────────────────────────────
    CalendarPage {
        id: calendarPageLayer
        z: 10
        x: panelRoot.activePage === 1 ? 16 : 16 + 60
        y: 16
        width: parent.width - 32
        height: parent.height - 44
        opacity: panelRoot.activePage === 1 ? 1 : 0
        visible: opacity > 0
        enabled: panelRoot.activePage === 1

        Behavior on x {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }
        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // INDICADOR DE PÁGINAS (PUNTOS ABAJO) & CONTROL SCROLL HORIZONTAL
    // ─────────────────────────────────────────────────────────────────────────
    MouseArea {
        id: pageWheelArea
        anchors.fill: parent
        z: 1
        propagateComposedEvents: true
        onClicked: (mouse) => { mouse.accepted = false }
        onPressed: (mouse) => { mouse.accepted = false }
        onReleased: (mouse) => { mouse.accepted = false }
        onWheel: (wheel) => {
            if (panelRoot.anySubmenuOpen) {
                wheel.accepted = false
                return
            }
            var dx = wheel.angleDelta.x
            var dy = wheel.angleDelta.y

            if (Math.abs(dx) > Math.abs(dy) || (wheel.modifiers & Qt.ShiftModifier)) {
                var delta = Math.abs(dx) > Math.abs(dy) ? dx : dy
                if (delta < 0 && panelRoot.activePage === 0) {
                    panelRoot.activePage = 1
                    wheel.accepted = true
                } else if (delta > 0 && panelRoot.activePage === 1) {
                    panelRoot.activePage = 0
                    wheel.accepted = true
                } else {
                    wheel.accepted = false
                }
            } else {
                wheel.accepted = false
            }
        }
    }

    Row {
        id: pageDotsRow
        z: 30
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 8
        visible: !panelRoot.anySubmenuOpen

        // Punto 0: Ajustes Rápidos & Notificaciones
        Rectangle {
            width: panelRoot.activePage === 0 ? 18 : 7
            height: 7
            radius: 3.5
            color: panelRoot.activePage === 0 ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.35)

            Behavior on width {
                enabled: Theme.animationsEnabled
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 200 }
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                onClicked: panelRoot.activePage = 0
            }
        }

        // Punto 1: Reloj y Calendario
        Rectangle {
            width: panelRoot.activePage === 1 ? 18 : 7
            height: 7
            radius: 3.5
            color: panelRoot.activePage === 1 ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.35)

            Behavior on width {
                enabled: Theme.animationsEnabled
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 200 }
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                onClicked: panelRoot.activePage = 1
            }
        }
    }
}
