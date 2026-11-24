import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import QtQuick.Effects
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 10

    SectionDivider { label: "Acción de Energía" }

    GridLayout {
        columns: 2
        Layout.fillWidth: true
        rowSpacing: 6
        columnSpacing: 6

        readonly property var actions: [
            { id: "shutdown", label: "Apagar", icon: "shutdown.svg" },
            { id: "reboot", label: "Reiniciar", icon: "reboot.svg" },
            { id: "suspend", label: "Suspender", icon: "suspend.svg" },
            { id: "logout", label: "Cerrar sesión", icon: "logout.svg" }
        ]

        Repeater {
            model: parent.actions

            Rectangle {
                Layout.fillWidth: true
                height: 36
                radius: 8
                readonly property bool isSelected: (root.stateRef && root.stateRef.powerAction === modelData.id)
                color: isSelected
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                    : (btnHover.hovered ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.06, 0.60)
                                        : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 0.35))
                border.color: isSelected
                    ? Theme.accent
                    : (btnHover.hovered ? Theme.muted : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                border.width: isSelected ? 1.5 : 1

                HoverHandler { id: btnHover }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8

                    Image {
                        source: Theme.iconsPath + modelData.icon
                        sourceSize: Qt.size(16, 16)
                        width: 16
                        height: 16
                        layer.enabled: root.visible && !GamemodeService.gamemodeActive
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: isSelected ? Theme.accent : Theme.text
                        }
                    }

                    Text {
                        text: modelData.label
                        color: isSelected ? Theme.accent : Theme.text
                        font {
                            family: Theme.fontFamily
                            pixelSize: 11
                            bold: isSelected
                        }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) {
                            root.stateRef.setPowerAction(modelData.id)
                        }
                    }
                }
            }
        }
    }

    SectionDivider { label: "Interacción del Botón" }

    SquishySwitch {
        label: "Animación Hover y Presionado"
        checked: root.stateRef ? root.stateRef.hoverPressEffects : true
        onToggled: val => {
            if (root.stateRef) {
                root.stateRef.setHoverPressEffects(val)
            }
        }
    }

    Text {
        text: "Habilita o deshabilita las animaciones de escala y brillo al interactuar con el botón. La solicitud de contraseña previa se configura mediante 'requirePowerAuth' en config/lockscreen.conf."
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }
}
