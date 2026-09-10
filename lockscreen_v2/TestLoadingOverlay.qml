import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import quickshell 1.0

PanelWindow {
    id: splashWindow
    required property ShellScreen screenTarget
    screen: screenTarget

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isDone ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "qs-lock-splash"
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"

    property bool isEdit: false
    property bool isDone: false
    signal dismissed()

    Rectangle {
        id: bgRect
        anchors.fill: parent
        color: Theme.color0

        // Ocultar cursor del mouse mientras se muestra la pantalla de carga
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.BlankCursor
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
        }

        opacity: splashWindow.isDone ? 0.0 : 1.0
        Behavior on opacity {
            NumberAnimation {
                duration: 250
                easing.type: Easing.InOutQuad
            }
        }
        onOpacityChanged: {
            if (opacity === 0.0) {
                splashWindow.dismissed()
            }
        }

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 16

            // Spinner animado (NumberAnimation estándar para cumplir reglas de rendimiento)
            Item {
                Layout.alignment: Qt.AlignHCenter
                width: 64
                height: 64

                // Anillo de fondo translúcido
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    border.width: 3
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                }

                // Indicador orbital
                Item {
                    id: spinnerRing
                    anchors.fill: parent

                    Rectangle {
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 10
                        height: 10
                        radius: 5
                        color: Theme.accent

                        layer.enabled: true
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: Theme.accent
                            shadowBlur: 0.8
                        }
                    }

                    NumberAnimation on rotation {
                        from: 0
                        to: 360
                        duration: 1100
                        loops: Animation.Infinite
                        running: !splashWindow.isDone
                    }
                }

                // Ícono central representativo del modo
                Image {
                    anchors.centerIn: parent
                    width: 26
                    height: 26
                    source: splashWindow.isEdit ? (Theme.iconsPath + "edit.svg") : (Theme.iconsPath + "lock.svg")
                    sourceSize: Qt.size(26, 26)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.accent
                    }
                }
            }

            // Título de estado
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: splashWindow.isEdit ? "Cargando Modo Editor..." : "Iniciando Pantalla de Bloqueo..."
                color: Theme.foreground
                font {
                    family: Theme.fontFamily
                    pixelSize: 17
                    bold: true
                }
            }

            // Subtítulo con el nombre del monitor
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: splashWindow.screenTarget ? splashWindow.screenTarget.name : ""
                color: Theme.muted
                font {
                    family: Theme.fontFamily
                    pixelSize: 12
                }
            }
        }
    }
}
