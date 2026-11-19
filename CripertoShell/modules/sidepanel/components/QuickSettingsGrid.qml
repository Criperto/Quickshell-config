import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

ColumnLayout {
    id: qsGrid
    Layout.fillWidth: true
    spacing: 14

    property Item panelRoot
    readonly property color _offText: (panelRoot && panelRoot.wifiOffTextColor !== undefined) ? panelRoot.wifiOffTextColor : Theme.text
    readonly property color _offMuted: Qt.rgba(_offText.r, _offText.g, _offText.b, 0.72)
    readonly property color _volAccent: Theme.readableOn(Theme.accent, (panelRoot && panelRoot.wifiOffColor !== undefined) ? panelRoot.wifiOffColor : Theme.surface, 4.0)
    property alias wifiButton: wifiBtn
    property alias btButton: btBtn
    property alias recordingButton: recBtn
    property alias volChevronBtn: volChevBtn

    RowLayout {
        Layout.fillWidth: true
        spacing: 14

        // ── BOTÓN WIFI ─────────────────────────────────────────
        Rectangle {
            id: wifiBtn
            Layout.fillWidth: true
            height: 52
            radius: 16
            color: panelRoot.activeWifiColor
            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
            }

            onXChanged: panelRoot.updateButtonGeom(wifiBtn, "wifiButtonGeom")
            onYChanged: panelRoot.updateButtonGeom(wifiBtn, "wifiButtonGeom")
            onWidthChanged: panelRoot.updateButtonGeom(wifiBtn, "wifiButtonGeom")
            onHeightChanged: panelRoot.updateButtonGeom(wifiBtn, "wifiButtonGeom")

            Component.onCompleted: panelRoot.updateButtonGeom(wifiBtn, "wifiButtonGeom")

            RowLayout {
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
                            panelRoot.openMorphMenu("wifi")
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
                                colorizationColor: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : qsGrid._offText
                            }
                        }

                        Text {
                            text: WifiState.wifiEnabled
                                ? (WifiState.currentSsid !== "" ? WifiState.currentSsid : "WI-FI")
                                : "WI-FI"
                            color: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : qsGrid._offText
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading; bold: true }
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }

                MouseArea {
                    width: 28; height: 28
                    Layout.alignment: Qt.AlignVCenter
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panelRoot.openMorphMenu("wifi")

                    Image {
                        anchors.centerIn: parent
                        width: 16; height: 16
                        source: Theme.iconsPath + "chevron-right.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : qsGrid._offText
                        }
                    }
                }
            }
        }

        // ── BOTÓN BLUETOOTH ─────────────────────────────────────
        Rectangle {
            id: btBtn
            Layout.fillWidth: true
            height: 52
            radius: 16
            color: panelRoot.activeBtColor
            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
            }

            onXChanged: panelRoot.updateButtonGeom(btBtn, "btButtonGeom")
            onYChanged: panelRoot.updateButtonGeom(btBtn, "btButtonGeom")
            onWidthChanged: panelRoot.updateButtonGeom(btBtn, "btButtonGeom")
            onHeightChanged: panelRoot.updateButtonGeom(btBtn, "btButtonGeom")

            Component.onCompleted: panelRoot.updateButtonGeom(btBtn, "btButtonGeom")

            RowLayout {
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
                            panelRoot.openMorphMenu("bt")
                        } else {
                            BluetoothState.togglePower()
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
                                colorizationColor: panelRoot.btEnabled ? Theme.textOn(Theme.accent) : qsGrid._offText
                            }
                        }

                        Text {
                            text: I18n.t("applets.bluetooth.title", "Bluetooth")
                            color: panelRoot.btEnabled ? Theme.textOn(Theme.accent) : qsGrid._offText
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading; bold: true }
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }

                MouseArea {
                    width: 28; height: 28
                    Layout.alignment: Qt.AlignVCenter
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panelRoot.openMorphMenu("bt")

                    Image {
                        anchors.centerIn: parent
                        width: 16; height: 16
                        source: Theme.iconsPath + "chevron-right.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: panelRoot.btEnabled ? Theme.textOn(Theme.accent) : qsGrid._offText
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
                            colorizationColor: panelRoot.nightlightActive ? Theme.textOn(Theme.accent) : qsGrid._offText
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1

                        Text {
                            text: I18n.t("applets.quicksettings.nightlight", "Luz nocturna")
                            color: panelRoot.nightlightActive ? Theme.textOn(Theme.accent) : qsGrid._offText
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading; bold: true }
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            id: nightlightSubText
                            text: panelRoot.nightlightSubtitle
                            color: panelRoot.nightlightActive
                                ? Qt.rgba(Theme.textOn(Theme.accent).r, Theme.textOn(Theme.accent).g, Theme.textOn(Theme.accent).b, 0.78)
                                : qsGrid._offMuted
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: false }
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
            id: recBtn
            Layout.fillWidth: true
            height: 52
            radius: 16
            color: panelRoot.recordingActive ? Qt.rgba(0.92, 0.15, 0.15, 1.0) : panelRoot.wifiOffColor
            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
            }

            Component.onCompleted: Qt.callLater(() => panelRoot.updateButtonGeom(recBtn, "recordingButtonGeom"))
            onXChanged: panelRoot.updateButtonGeom(recBtn, "recordingButtonGeom")
            onYChanged: panelRoot.updateButtonGeom(recBtn, "recordingButtonGeom")
            onWidthChanged: panelRoot.updateButtonGeom(recBtn, "recordingButtonGeom")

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
                                panelRoot.openMorphMenu("recording")
                            } else {
                                if (panelRoot.recordingActive) {
                                    RecordingState.stop()
                                } else {
                                    panelRoot.openMorphMenu("recording")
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
                                    colorizationColor: panelRoot.recordingActive ? "#ffffff" : qsGrid._offText
                                }
                            }

                            Text {
                                text: I18n.t("applets.quicksettings.recording", "Grabación")
                                color: panelRoot.recordingActive ? "#ffffff" : qsGrid._offText
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading; bold: true }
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
                    onClicked: panelRoot.openMorphMenu("recording")

                    Image {
                        anchors.centerIn: parent
                        width: 14; height: 14
                        source: Theme.iconsPath + "chevron-right.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: panelRoot.recordingActive ? "#ffffff" : qsGrid._offMuted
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
        color: panelRoot.wifiOffColor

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
                        colorizationColor: qsGrid._volAccent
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
                color: Qt.rgba(qsGrid._offText.r, qsGrid._offText.g, qsGrid._offText.b, 0.85)
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading; bold: true }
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
                id: volChevBtn
                width: 38; height: 38
                radius: 14
                clip: true
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                opacity: panelRoot.morphingVolCardElevated ? 0 : 1

                Component.onCompleted: Qt.callLater(() => panelRoot.updateButtonGeom(volChevBtn, "volButtonGeom"))
                onXChanged: panelRoot.updateButtonGeom(volChevBtn, "volButtonGeom")
                onYChanged: panelRoot.updateButtonGeom(volChevBtn, "volButtonGeom")
                onWidthChanged: panelRoot.updateButtonGeom(volChevBtn, "volButtonGeom")

                Image {
                    id: volChevronIcon
                    anchors.centerIn: parent
                    width: 16; height: 16
                    source: Theme.iconsPath + "chevron-right.svg"
                    sourceSize: Qt.size(16, 16)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: qsGrid._volAccent
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panelRoot.openMorphMenu("vol")
                }
            }
        }
    }
}
