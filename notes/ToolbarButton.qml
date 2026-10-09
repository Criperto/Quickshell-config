// ToolbarButton.qml — Botón reusable para la barra de herramientas del editor Markdown
import QtQuick
import QtQuick.Effects
import quickshell 1.0
import "."
import "EditorActions.js" as EA

Rectangle {
    id: root

    property string actionId: ""
    property string iconSource: ""
    property string textLabel: ""
    property bool underlineText: false
    property string tooltipLabel: ""
    property string tooltipShortcut: ""
    property bool active: false
    property var tooltipLayer: null

    signal clicked()

    readonly property string resolvedLabel: {
        if (root.actionId) return EA.getLabel(root.actionId, I18n);
        return root.tooltipLabel;
    }

    readonly property string resolvedShortcut: {
        if (root.actionId) return EA.getShortcut(root.actionId);
        return root.tooltipShortcut;
    }

    width: 30
    height: 30
    radius: 8

    color: active
        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
        : (mouseArea.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent")

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 120 }
    }

    Image {
        id: iconImg
        visible: root.iconSource !== ""
        anchors.centerIn: parent
        width: 16
        height: 16
        source: root.iconSource
        sourceSize: Qt.size(16, 16)
        layer.enabled: true
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: root.active ? Theme.accent : (mouseArea.containsMouse ? Theme.accent : Theme.text)
        }
    }

    Text {
        id: lblText
        visible: root.iconSource === "" && root.textLabel !== ""
        anchors.centerIn: parent
        text: root.textLabel
        font.bold: true
        font.underline: root.underlineText
        font.pixelSize: Theme.fontSizeCaption + 1
        font.family: Theme.fontFamily
        color: root.active ? Theme.accent : (mouseArea.containsMouse ? Theme.accent : Theme.text)
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: {
            if (root.tooltipLayer) {
                root.tooltipLayer.showTooltip(root, root.resolvedLabel, root.resolvedShortcut);
            }
        }
        onExited: {
            if (root.tooltipLayer) {
                root.tooltipLayer.hideTooltip();
            }
        }
        onClicked: {
            if (root.tooltipLayer) {
                root.tooltipLayer.hideTooltip();
            }
            root.clicked();
        }
    }
}
