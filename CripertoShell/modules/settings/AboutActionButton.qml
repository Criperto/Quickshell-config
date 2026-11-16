// AboutActionButton.qml — botón de enlace externo reutilizable en vistas "Acerca de".

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

Rectangle {
    id: btn

    property string icon: ""
    property string label: ""
    property string url: ""
    property color baseColor: Theme.accent
    property color foregroundColor: Theme.accent

    readonly property real _h: baseColor.hsvHue >= 0 ? baseColor.hsvHue : 0
    readonly property real _s: baseColor.hsvSaturation
    readonly property real _v: baseColor.hsvValue

    visible: url !== ""
    implicitHeight: 46
    radius: 10
    color: actMa.pressed
        ? Qt.hsva(_h, _s, Math.min(1, _v + 0.12), 0.45)
        : actHov.hovered
            ? Qt.hsva(_h, _s, _v, 0.34)
            : Qt.hsva(_h, _s, _v, 0.22)
    border.width: 1
    border.color: actMa.pressed
        ? Qt.hsva(_h, _s, _v, 0.60)
        : actHov.hovered
            ? Qt.hsva(_h, _s, _v, 0.48)
            : Qt.hsva(_h, _s, _v, 0.26)
    scale: actMa.pressed ? 0.98 : 1.0

    HoverHandler {
        id: actHov
    }

    RowLayout {
        anchors {
            fill: parent
            leftMargin: 14
            rightMargin: 14
        }
        spacing: 12

        Image {
            width: 18
            height: 18
            source: btn.icon !== "" ? (Theme.iconsPath + btn.icon) : ""
            sourceSize: Qt.size(18, 18)
            layer.enabled: true

            layer.effect: MultiEffect {
                colorization: 1
                colorizationColor: btn.foregroundColor
            }
        }

        Text {
            Layout.fillWidth: true
            text: btn.label
            color: btn.foregroundColor
            elide: Text.ElideRight

            font {
                pixelSize: Theme.fontSizeBody
                bold: true
                family: Theme.fontFamily
            }
        }

        Image {
            width: 14
            height: 14
            source: Theme.iconsPath + "chevron-right.svg"
            sourceSize: Qt.size(14, 14)
            layer.enabled: true

            layer.effect: MultiEffect {
                colorization: 1
                colorizationColor: btn.foregroundColor
            }
        }
    }

    MouseArea {
        id: actMa

        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (!btn.url || btn.url === "" || btn.url.charAt(0) === "{")
                return;
            Qt.openUrlExternally(btn.url);
        }
    }

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 100 }
    }

    Behavior on border.color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 100 }
    }

    Behavior on scale {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
    }
}
