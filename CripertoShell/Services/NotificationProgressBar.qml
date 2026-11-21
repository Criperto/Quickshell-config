import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

Item {
    id: root

    property int progressValue: -1
    property bool compact: false
    property int rowHeight: 14
    property int barHeight: 6
    property real barRadius: 3
    property int labelPixelSize: Theme.fontSizeSmall
    property bool animateWidth: true

    readonly property real clampedProgress: Math.max(0, Math.min(100, root.progressValue))

    implicitHeight: root.compact ? 3 : root.rowHeight

    // Modo micro-barra colapsada (sin etiqueta de porcentaje)
    Rectangle {
        anchors.fill: parent
        radius: 1.5
        clip: true
        visible: root.compact
        color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)

        Rectangle {
            height: parent.height
            radius: parent.radius
            width: parent.width * root.clampedProgress / 100
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Theme.accent }
                GradientStop { position: 1.0; color: Theme.success }
            }
            Behavior on width {
                enabled: root.animateWidth && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
        }
    }

    // Modo expandido con etiqueta de porcentaje
    RowLayout {
        anchors.fill: parent
        visible: !root.compact
        spacing: 6

        Item {
            Layout.fillWidth: true
            height: root.barHeight
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                anchors.fill: parent
                radius: root.barRadius
                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)

                Rectangle {
                    width: parent.width * root.clampedProgress / 100
                    height: parent.height
                    radius: parent.radius
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Theme.accent }
                        GradientStop { position: 1.0; color: Theme.success }
                    }
                    Behavior on width {
                        enabled: root.animateWidth && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                    }
                }
            }
        }

        Text {
            text: root.progressValue + "%"
            color: Theme.success
            Layout.alignment: Qt.AlignVCenter
            font {
                family: Theme.fontFamily
                pixelSize: root.labelPixelSize
                bold: true
            }
        }
    }
}
