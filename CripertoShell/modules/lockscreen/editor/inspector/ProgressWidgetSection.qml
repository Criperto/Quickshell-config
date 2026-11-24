import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 10

    SectionDivider { label: "Estilo Visual" }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: [
                { id: "bar", label: "Barra Lineal" },
                { id: "ring", label: "Anillo Circular" }
            ]
            delegate: Rectangle {
                id: stChip
                required property var modelData
                readonly property bool isCur: (root.stateRef ? root.stateRef.progressStyle : "bar") === modelData.id
                Layout.fillWidth: true
                height: 28
                radius: 6
                color: isCur ? Theme.accent : (stHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1

                HoverHandler { id: stHov }
                Text {
                    anchors.centerIn: parent
                    text: stChip.modelData.label
                    color: stChip.isCur ? Theme.surface : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 10; bold: stChip.isCur }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.progressStyle = stChip.modelData.id
                    }
                }
            }
        }
    }

    SectionDivider { label: "Fuente de Datos" }

    Flow {
        Layout.fillWidth: true
        spacing: 5

        Repeater {
            model: [
                { id: "mediaProgress", label: "Audio" },
                { id: "battery",       label: "Batería" },
                { id: "cpuUsage",      label: "CPU %" },
                { id: "ramUsage",      label: "RAM %" },
                { id: "dayProgress",   label: "Día" },
                { id: "volume",        label: "Volumen" },
                { id: "custom",        label: "Expresión" }
            ]
            delegate: Rectangle {
                id: srcChip
                required property var modelData
                readonly property bool isCur: (root.stateRef ? root.stateRef.progressSource : "mediaProgress") === modelData.id
                height: 24
                implicitWidth: srcTxt.implicitWidth + 14
                radius: 6
                color: isCur ? Theme.accent : (srcHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1

                HoverHandler { id: srcHov }
                Text {
                    id: srcTxt
                    anchors.centerIn: parent
                    text: srcChip.modelData.label
                    color: srcChip.isCur ? Theme.surface : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 9; bold: srcChip.isCur }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.progressSource = srcChip.modelData.id
                    }
                }
            }
        }
    }

    KitchenSinkSlider {
        label: "Grosor"
        propertyKey: "progressThickness"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.progressThickness : 8
        from: 2; to: 40; stepSize: 1; decimals: 0; suffix: " px"
        onValueModified: val => {
            if (root.stateRef) root.stateRef.progressThickness = val
        }
    }

    SquishySwitch {
        label: "Mostrar porcentaje (%)"
        checked: root.stateRef ? root.stateRef.progressShowLabel : true
        onToggled: val => {
            if (root.stateRef) root.stateRef.progressShowLabel = val
        }
    }
}
