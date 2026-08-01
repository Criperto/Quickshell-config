// ─────────────────────────────────────────────────────────────────────────────
// SidePanelContent.qml — Contenido principal del nuevo Side Panel
// ─────────────────────────────────────────────────────────────────────────────

import "."
import "../.."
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

    signal closeRequested()

    property bool wifiMenuOpen: false
    property var  wifiButtonGeom: ({ x: 16, y: 100, width: 184, height: 52 })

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

    // Colores dinámicos para botón y menú WiFi
    readonly property color wifiButtonColor: WifiState.wifiEnabled
        ? Theme.accent
        : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

    readonly property color wifiMenuColor: WifiState.wifiEnabled
        ? Theme.accent
        : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.05, 0.95)

    // ─────────────────────────────────────────────────────────────────────────
    // FUNCIONES Y ANIMACIONES SEQUENTIALES PARA ABRIR Y CERRAR EL MENÚ WIFI
    // ─────────────────────────────────────────────────────────────────────────
    function openWifiMenu() {
        if (wifiMenuOpen) return
        wifiMenuOpen = true
        closeWifiMenuAnim.stop()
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

    function resetSubmenus() {
        openWifiMenuAnim.stop()
        closeWifiMenuAnim.stop()
        wifiMenuOpen = false
        wifiDetailView.opacity = 0
        wifiDetailView.visible = false
        morphingWifiCard.visible = false
        morphingWifiCard.x = wifiButtonGeom.x
        morphingWifiCard.y = wifiButtonGeom.y
        morphingWifiCard.width = wifiButtonGeom.width
        morphingWifiCard.height = wifiButtonGeom.height
        morphingWifiCard.radius = 16
        morphingWifiCard.color = wifiButtonColor
        mainContentLayer.opacity = 1
        mainContentLayer.enabled = true
    }

    SequentialAnimation {
        id: openWifiMenuAnim

        NumberAnimation {
            target: mainContentLayer
            property: "opacity"
            to: 0
            duration: 180
            easing.type: Easing.OutCubic
        }

        ParallelAnimation {
            NumberAnimation { target: morphingWifiCard; property: "x"; to: 16; duration: 320; easing.type: Easing.OutCubic }
            NumberAnimation { target: morphingWifiCard; property: "y"; to: 16; duration: 320; easing.type: Easing.OutCubic }
            NumberAnimation { target: morphingWifiCard; property: "width"; to: panelRoot.width - 32; duration: 320; easing.type: Easing.OutCubic }
            NumberAnimation { target: morphingWifiCard; property: "height"; to: panelRoot.height - 32; duration: 320; easing.type: Easing.OutCubic }
            NumberAnimation { target: morphingWifiCard; property: "radius"; to: 22; duration: 320; easing.type: Easing.OutCubic }
            ColorAnimation  { target: morphingWifiCard; property: "color"; to: panelRoot.wifiMenuColor; duration: 320 }
        }

        ScriptAction { script: wifiDetailView.visible = true }

        NumberAnimation {
            target: wifiDetailView
            property: "opacity"
            to: 1
            duration: 200
            easing.type: Easing.OutCubic
        }
    }

    SequentialAnimation {
        id: closeWifiMenuAnim

        NumberAnimation {
            target: wifiDetailView
            property: "opacity"
            to: 0
            duration: 180
            easing.type: Easing.OutCubic
        }

        ScriptAction { script: wifiDetailView.visible = false }

        ParallelAnimation {
            NumberAnimation { target: morphingWifiCard; property: "x"; to: panelRoot.wifiButtonGeom.x; duration: 320; easing.type: Easing.OutCubic }
            NumberAnimation { target: morphingWifiCard; property: "y"; to: panelRoot.wifiButtonGeom.y; duration: 320; easing.type: Easing.OutCubic }
            NumberAnimation { target: morphingWifiCard; property: "width"; to: panelRoot.wifiButtonGeom.width; duration: 320; easing.type: Easing.OutCubic }
            NumberAnimation { target: morphingWifiCard; property: "height"; to: panelRoot.wifiButtonGeom.height; duration: 320; easing.type: Easing.OutCubic }
            NumberAnimation { target: morphingWifiCard; property: "radius"; to: 16; duration: 320; easing.type: Easing.OutCubic }
            ColorAnimation  { target: morphingWifiCard; property: "color"; to: panelRoot.wifiButtonColor; duration: 320 }
        }

        NumberAnimation {
            target: mainContentLayer
            property: "opacity"
            to: 1
            duration: 200
            easing.type: Easing.OutCubic
        }

        ScriptAction {
            script: {
                mainContentLayer.enabled = true
                morphingWifiCard.visible = false
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CAPA PRINCIPAL DE ELEMENTOS (Batería, Ajustes Rápidos, Notificaciones)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: mainContentLayer
        anchors.fill: parent
        anchors.margins: 16
        opacity: 1
        enabled: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 16

            // ── 1. SECCIÓN DE BATERÍA (Condicional) ─────────────────────────
            Rectangle {
                id: batteryCard
                Layout.fillWidth: true
                visible: BatteryState.hasBattery
                implicitHeight: visible ? batteryLayout.implicitHeight + 24 : 0
                radius: 18
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                border.width: 1
                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

                ColumnLayout {
                    id: batteryLayout
                    anchors {
                        top: parent.top; topMargin: 12
                        left: parent.left; leftMargin: 16
                        right: parent.right; rightMargin: 16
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

                        Rectangle {
                            width: 52; height: 32; radius: 16
                            color: BatteryState.state === 1
                                ? Theme.accent
                                : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

                            Image {
                                anchors.centerIn: parent
                                width: 18; height: 18
                                source: Theme.iconsPath + (BatteryState.state === 1 ? "bolt.svg" : "battery.svg")
                                sourceSize: Qt.size(18, 18)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: BatteryState.state === 1 ? Theme.textOn(Theme.accent) : Theme.text
                                }
                            }
                        }
                    }

                    Text {
                        text: {
                            if (BatteryState.state === 1) {
                                var rateStr = BatteryState.changeRate > 0 ? " a " + Math.round(BatteryState.changeRate) + "W" : ""
                                var timeStr = BatteryState.estimatedSeconds > 0 ? " - " + formatSeconds(BatteryState.estimatedSeconds) + " para completar" : ""
                                return "Cargando" + rateStr + timeStr
                            } else if (BatteryState.state === 4) {
                                return "Completamente cargado"
                            } else {
                                var disRateStr = BatteryState.changeRate < 0 ? " (" + Math.abs(Math.round(BatteryState.changeRate)) + "W)" : ""
                                var disTimeStr = BatteryState.estimatedSeconds > 0 ? " - " + formatSeconds(BatteryState.estimatedSeconds) + " restantes" : ""
                                return "Desconectado" + disRateStr + disTimeStr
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
                    spacing: 8
                    Image {
                        width: 16; height: 16
                        source: Theme.iconsPath + "settings.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.text
                        }
                    }
                    Text {
                        text: "Ajustes Rápidos"
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14

                    // ── BOTÓN WIFI ─────────────────────────────────────────
                    Rectangle {
                        id: wifiButton
                        Layout.fillWidth: true
                        height: 52
                        radius: 16
                        color: panelRoot.wifiButtonColor

                        onXChanged: updateWifiGeom()
                        onYChanged: updateWifiGeom()
                        onWidthChanged: updateWifiGeom()
                        onHeightChanged: updateWifiGeom()

                        Component.onCompleted: updateWifiGeom()

                        function updateWifiGeom() {
                            var pt = wifiButton.mapToItem(panelRoot, 0, 0)
                            panelRoot.wifiButtonGeom = {
                                x: pt.x,
                                y: pt.y,
                                width: wifiButton.width,
                                height: wifiButton.height
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 8
                            spacing: 8

                            MouseArea {
                                Layout.fillWidth: true
                                Layout.fillHeight: parent.height
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton

                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        panelRoot.openWifiMenu()
                                    } else {
                                        WifiState.wifiEnabled = !WifiState.wifiEnabled
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 8

                                    Image {
                                        width: 18; height: 18
                                        source: Theme.iconsPath + (WifiState.wifiEnabled ? "wifi-3.svg" : "wifi-off.svg")
                                        sourceSize: Qt.size(18, 18)
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : Theme.text
                                        }
                                    }

                                    Text {
                                        text: WifiState.wifiEnabled
                                            ? (WifiState.currentSsid !== "" ? WifiState.currentSsid : "Wi-Fi")
                                            : "WIFI OFF"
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
                        color: panelRoot.btEnabled
                            ? Theme.accent
                            : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 8
                            spacing: 8

                            MouseArea {
                                Layout.fillWidth: true
                                Layout.fillHeight: parent.height
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (panelRoot.btAdapter) {
                                        panelRoot.btAdapter.enabled = !panelRoot.btAdapter.enabled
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
                                        text: panelRoot.btEnabled ? "Bluetooth" : "Bluetooth OFF"
                                        color: panelRoot.btEnabled ? Theme.textOn(Theme.accent) : Theme.text
                                        font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }
                            }

                            Image {
                                width: 16; height: 16
                                Layout.alignment: Qt.AlignVCenter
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
                            radius: 12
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

                        // Botón Chevron Mixer
                        Rectangle {
                            width: 38; height: 38
                            radius: 12
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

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

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: AppletManager.triggerByName("volume")
                            }
                        }
                    }
                }
            }

            // ── 3. SECCIÓN NOTIFICACIONES (Importado directamente de NotificationApplet.qml) ──
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                // Encabezado Notificaciones [Notificaciones] [DND] [Limpiar]
                RowLayout {
                    Layout.fillWidth: true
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
                    radius: 10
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
                        readonly property int firstVisibleIndex: indexAt(2, contentY + 2)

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

                            property real baseCenter: 0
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
                                NumberAnimation { duration: 500; easing.type: Easing.OutElastic; easing.amplitude: 1.0; easing.period: 0.6 }
                            }
                            Behavior on dragX {
                                enabled: Theme.animationsEnabled && (typeof dragHandler !== "undefined" && !dragHandler.active)
                                NumberAnimation { duration: 400; easing.type: Easing.OutBack; easing.overshoot: 1.5 }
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

                            width:  ListView.view.width - 4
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

                                    Rectangle {
                                        visible: notifDel.itemUrgency === 2 || notifDel.itemUrgency === 0
                                        width:   urgText.implicitWidth + 8; height: 14; radius: 7
                                        color: notifDel.itemUrgency === 2
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                                            : Qt.rgba(Theme.muted.r, Theme.muted.g, Theme.muted.b, 0.15)
                                        border.color: notifDel.itemUrgency === 2 ? Theme.accent : Theme.muted
                                        border.width: 1
                                        Text {
                                            id: urgText
                                            anchors.centerIn: parent
                                            text: notifDel.itemUrgency === 2
                                                ? I18n.t("applets.notifications.urgent")
                                                : I18n.t("osd.urgency_low")
                                            color: notifDel.itemUrgency === 2 ? Theme.accent : Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: 8; bold: true }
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

        x: panelRoot.wifiButtonGeom.x
        y: panelRoot.wifiButtonGeom.y
        width: panelRoot.wifiButtonGeom.width
        height: panelRoot.wifiButtonGeom.height
        radius: 16
        color: panelRoot.wifiButtonColor

        readonly property color contentTextColor: Theme.textOn(morphingWifiCard.color)

        clip: true
        visible: false

        // ─────────────────────────────────────────────────────────────────────
        // VISTA DETALLADA DEL MENÚ WIFI
        // ─────────────────────────────────────────────────────────────────────
        Item {
            id: wifiDetailView
            anchors.fill: parent
            anchors.margins: 16
            opacity: 0
            visible: false

            property var wifiNetworks: []

            Process {
                id: scanWifiProc
                command: ["/bin/sh", "-c", "LC_ALL=C nmcli -t -e no -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan no 2>/dev/null"]
                running: false
                property var tempLines: []

                stdout: SplitParser {
                    onRead: line => {
                        if (line.trim() !== "") scanWifiProc.tempLines.push(line.trim())
                    }
                }
                onRunningChanged: {
                    if (running) {
                        scanWifiProc.tempLines = []
                    } else {
                        var parsed = []
                        for (var i = 0; i < scanWifiProc.tempLines.length; i++) {
                            var parts = scanWifiProc.tempLines[i].split(":")
                            if (parts.length >= 3) {
                                var inUse = parts[0] === "*"
                                var ssid = parts[1]
                                var signal = parseInt(parts[2]) || 0
                                var sec = parts.length > 3 ? parts[3] : ""
                                if (ssid !== "" && ssid !== "--") {
                                    parsed.push({ inUse: inUse, ssid: ssid, signal: signal, security: sec })
                                }
                            }
                        }
                        wifiDetailView.wifiNetworks = parsed
                    }
                }
            }

            Timer {
                id: scanTimer
                interval: 4000
                running: panelRoot.wifiMenuOpen && WifiState.wifiEnabled
                repeat: true
                triggeredOnStart: true
                onTriggered: scanWifiProc.running = true
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 14

                // ── HEADER VISTA WIFI: [chevron-left.svg SALIR] [Wi-Fi • SSID] [Switch Toggle]
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        width: 32; height: 32; radius: 16
                        color: backHov.hovered ? Qt.rgba(1, 1, 1, 0.2) : Qt.rgba(1, 1, 1, 0.1)

                        Image {
                            anchors.centerIn: parent
                            width: 18; height: 18
                            source: Theme.iconsPath + "chevron-left.svg"
                            sourceSize: Qt.size(18, 18)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: morphingWifiCard.contentTextColor
                            }
                        }

                        HoverHandler { id: backHov }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panelRoot.closeWifiMenu()
                        }
                    }

                    Image {
                        width: 20; height: 20
                        source: Theme.iconsPath + (WifiState.wifiEnabled ? "wifi-3.svg" : "wifi-off.svg")
                        sourceSize: Qt.size(20, 20)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: morphingWifiCard.contentTextColor
                        }
                    }

                    Text {
                        text: "Wi-Fi * " + (WifiState.currentSsid !== "" ? WifiState.currentSsid : "Wi-Fi")
                        color: morphingWifiCard.contentTextColor
                        font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }

                    // Switch ON/OFF
                    Rectangle {
                        width: 38; height: 22; radius: 11
                        color: WifiState.wifiEnabled ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(0, 0, 0, 0.4)

                        Rectangle {
                            width: 16; height: 16; radius: 8
                            color: morphingWifiCard.contentTextColor
                            anchors.verticalCenter: parent.verticalCenter
                            x: WifiState.wifiEnabled ? parent.width - width - 3 : 3
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: WifiState.wifiEnabled = !WifiState.wifiEnabled
                        }
                    }
                }

                // ── CONTENIDO PRINCIPAL DE LA LISTA WIFI ─────────────────────
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.centerIn: parent
                        visible: !WifiState.wifiEnabled
                        text: "No hay redes disponibles."
                        color: Qt.hsva(morphingWifiCard.contentTextColor.hsvHue, morphingWifiCard.contentTextColor.hsvSaturation, morphingWifiCard.contentTextColor.hsvValue, 0.6)
                        font { family: Theme.fontFamily; pixelSize: 13 }
                    }

                    ScrollView {
                        anchors.fill: parent
                        visible: WifiState.wifiEnabled
                        clip: true

                        ColumnLayout {
                            width: parent.width
                            spacing: 8

                            Rectangle {
                                Layout.fillWidth: true
                                height: 50
                                radius: 14
                                visible: WifiState.isConnected && WifiState.currentSsid !== ""
                                color: Qt.rgba(0, 0, 0, 0.25)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 10

                                    Image {
                                        width: 18; height: 18
                                        source: Theme.iconsPath + "wifi-3.svg"
                                        sourceSize: Qt.size(18, 18)
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: morphingWifiCard.contentTextColor
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            text: WifiState.currentSsid
                                            color: morphingWifiCard.contentTextColor
                                            font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: "Conectado"
                                            color: Qt.hsva(morphingWifiCard.contentTextColor.hsvHue, morphingWifiCard.contentTextColor.hsvSaturation, morphingWifiCard.contentTextColor.hsvValue, 0.7)
                                            font { family: Theme.fontFamily; pixelSize: 10 }
                                        }
                                    }

                                    Image {
                                        width: 14; height: 14
                                        source: Theme.iconsPath + "lock.svg"
                                        sourceSize: Qt.size(14, 14)
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: morphingWifiCard.contentTextColor
                                        }
                                    }
                                }
                            }

                            Repeater {
                                model: wifiDetailView.wifiNetworks

                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 40
                                    radius: 10
                                    color: itemMa.hovered ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(1, 1, 1, 0.05)

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 10

                                        Image {
                                            width: 16; height: 16
                                            source: Theme.iconsPath + (modelData.signal > 60 ? "wifi-3.svg" : (modelData.signal > 30 ? "wifi-2.svg" : "wifi-1.svg"))
                                            sourceSize: Qt.size(16, 16)
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: morphingWifiCard.contentTextColor
                                            }
                                        }

                                        Text {
                                            text: modelData.ssid
                                            color: morphingWifiCard.contentTextColor
                                            font { family: Theme.fontFamily; pixelSize: 12 }
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }

                                        Image {
                                            width: 14; height: 14
                                            visible: modelData.security !== "" && modelData.security !== "--"
                                            source: Theme.iconsPath + "lock.svg"
                                            sourceSize: Qt.size(14, 14)
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: morphingWifiCard.contentTextColor
                                            }
                                        }
                                    }

                                    HoverHandler { id: itemMa }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var proc = Qt.createQmlObject('import Quickshell.Io 1.0; Process { command: ["nmcli", "dev", "wifi", "connect", "' + modelData.ssid + '"]; running: true }', wifiDetailView)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ── BOTÓN INFERIOR: [Gestionar WiFi] ─────────────────────────
                Rectangle {
                    Layout.fillWidth: true
                    height: 42
                    radius: 12
                    color: Qt.rgba(0, 0, 0, 0.3)

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 6

                        Image {
                            width: 14; height: 14
                            source: Theme.iconsPath + "settings.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: morphingWifiCard.contentTextColor
                            }
                        }

                        Text {
                            text: "Gestionar WiFi"
                            color: morphingWifiCard.contentTextColor
                            font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var proc = Qt.createQmlObject('import Quickshell.Io 1.0; Process { command: ["/usr/bin/qs", "ipc", "call", "configApp", "select", "wifi"]; running: true }', wifiDetailView)
                        }
                    }
                }
            }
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
}
