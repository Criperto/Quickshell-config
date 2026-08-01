// ─────────────────────────────────────────────────────────────────────────────
// QuickSettingsRow.qml — Fila de accesos rápidos (Wi-Fi, Bluetooth, Volumen)
// ─────────────────────────────────────────────────────────────────────────────

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import "../../.."

ColumnLayout {
    id: root

    required property Item panelRoot

    spacing: 10

    // Header Sección Ajustes Rápidos
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: I18n.t("applets.quicksettings.title", "Ajustes Rápidos")
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 14; bold: true }
        }
    }

    // Fila de 3 Botones Principales (Wi-Fi, Bluetooth, Volumen)
    RowLayout {
        Layout.fillWidth: true
        spacing: 14

        // ── 1. BOTÓN WIFI (ORIGEN DEL MORPHING) ───────────────────────────
        Rectangle {
            id: wifiBtn
            Layout.fillWidth: true
            height: 48
            radius: 14
            color: panelRoot.wifiMenuOpen ? Qt.rgba(0,0,0,0) : panelRoot.activeWifiColor

            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 200 }
            }

            function syncGeom() {
                panelRoot.updateWifiGeom(wifiBtn)
            }

            Component.onCompleted: Qt.callLater(syncGeom)
            onXChanged: syncGeom()
            onYChanged: syncGeom()
            onWidthChanged: syncGeom()

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 8
                spacing: 8
                opacity: panelRoot.wifiMenuOpen ? 0.0 : 1.0

                Behavior on opacity {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 150 }
                }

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
                            source: Theme.iconsPath + (WifiState.wifiEnabled ? (WifiState.signalLevel === 1 ? "wifi-1.svg" : (WifiState.signalLevel === 2 ? "wifi-2.svg" : "wifi-3.svg")) : "wifi-off.svg")
                            sourceSize: Qt.size(18, 18)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : Theme.text
                            }
                        }

                        Text {
                            text: WifiState.wifiEnabled ? (WifiState.currentSsid !== "" ? WifiState.currentSsid : "WI-FI") : "WI-FI"
                            color: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }

                // Chevron desplegable
                MouseArea {
                    width: 28; height: 28
                    Layout.alignment: Qt.AlignVCenter
                    cursorShape: Qt.PointingHandCursor

                    onClicked: panelRoot.openWifiMenu()

                    Rectangle {
                        anchors.fill: parent; radius: 8
                        color: chevHov.containsMouse ? Qt.rgba(1,1,1,0.14) : "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            source: Theme.iconsPath + "chevron-right.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: WifiState.wifiEnabled ? Theme.textOn(Theme.accent) : Theme.text
                            }
                        }
                        HoverHandler { id: chevHov }
                    }
                }
            }
        }

        // ── 2. BOTÓN BLUETOOTH ──────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            height: 48
            radius: 14
            color: panelRoot.btEnabled ? Theme.accent : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1.0, Theme.surface.hsvValue + 0.06), 1.0)

            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 200 }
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
                            panelRoot.openBluetoothMenu()
                        } else {
                            panelRoot.toggleBluetooth()
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        spacing: 8

                        Image {
                            width: 18; height: 18
                            source: Theme.iconsPath + (panelRoot.btEnabled ? "bluetooth.svg" : "bluetooth-off.svg")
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

                // Chevron desplegable
                MouseArea {
                    width: 28; height: 28
                    Layout.alignment: Qt.AlignVCenter
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panelRoot.openBluetoothMenu()

                    Rectangle {
                        anchors.fill: parent; radius: 8
                        color: btChevHov.containsMouse ? Qt.rgba(1,1,1,0.14) : "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            source: Theme.iconsPath + "chevron-right.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: panelRoot.btEnabled ? Theme.textOn(Theme.accent) : Theme.text
                            }
                        }
                        HoverHandler { id: btChevHov }
                    }
                }
            }
        }

        // ── 3. BOTÓN MEZCLADOR / VOLUMEN RÁPIDO ────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            height: 48
            radius: 14
            color: panelRoot.volumeMuted ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1.0, Theme.surface.hsvValue + 0.06), 1.0) : Theme.accent

            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 200 }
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
                            panelRoot.openAudioMixer()
                        } else {
                            panelRoot.toggleMute()
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        spacing: 8

                        Image {
                            width: 18; height: 18
                            source: Theme.iconsPath + (panelRoot.volumeMuted ? "audio-volume-muted.svg" : (panelRoot.volumeLevel > 0.5 ? "audio-volume-high.svg" : "audio-volume-low.svg"))
                            sourceSize: Qt.size(18, 18)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: !panelRoot.volumeMuted ? Theme.textOn(Theme.accent) : Theme.text
                            }
                        }

                        Text {
                            text: panelRoot.volumeMuted ? "Silenciado" : Math.round((panelRoot.volumeLevel || 0) * 100) + "%"
                            color: !panelRoot.volumeMuted ? Theme.textOn(Theme.accent) : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }

                // Chevron mezclador
                MouseArea {
                    width: 28; height: 28
                    Layout.alignment: Qt.AlignVCenter
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panelRoot.openAudioMixer()

                    Rectangle {
                        anchors.fill: parent; radius: 8
                        color: volChevHov.containsMouse ? Qt.rgba(1,1,1,0.14) : "transparent"
                        Image {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            source: Theme.iconsPath + "chevron-right.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: !panelRoot.volumeMuted ? Theme.textOn(Theme.accent) : Theme.text
                            }
                        }
                        HoverHandler { id: volChevHov }
                    }
                }
            }
        }
    }
}
