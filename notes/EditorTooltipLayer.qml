// EditorTooltipLayer.qml — Capa única flotante de tooltips para el editor en la raíz del contenedor
import QtQuick
import QtQuick.Effects
import quickshell 1.0

Item {
    id: root
    anchors.fill: parent
    z: 9999
    enabled: false // Permite que los clics atraviesen la capa hacia los controles inferiores

    property var targetItem: null
    property string label: ""
    property string shortcut: ""
    property bool active: false

    Timer {
        id: showDelayTimer
        interval: 450
        repeat: false
        onTriggered: {
            if (root.targetItem) {
                root.active = true;
            }
        }
    }

    function showTooltip(target, lbl, sc) {
        if (!target) return;
        if (root.targetItem === target && root.active) {
            root.label = lbl || "";
            root.shortcut = sc || "";
            return;
        }
        root.targetItem = target;
        root.label = lbl || "";
        root.shortcut = sc || "";
        root.active = false;
        showDelayTimer.restart();
    }

    function hideTooltip() {
        showDelayTimer.stop();
        root.active = false;
        root.targetItem = null;
        root.label = "";
        root.shortcut = "";
    }

    readonly property var targetPos: {
        if (!root.targetItem || !root.targetItem.visible) return null;
        try {
            return root.targetItem.mapToItem(root, 0, 0);
        } catch(e) {
            return null;
        }
    }

    Rectangle {
        id: tipBg
        visible: root.active && (root.label !== "" || root.shortcut !== "") && root.targetPos !== null
        opacity: visible ? 1.0 : 0.0

        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 120 }
        }

        width: tipCol.implicitWidth + 18
        height: tipCol.implicitHeight + 10
        radius: 7
        color: Qt.rgba(0.08, 0.08, 0.12, 0.97)
        border.color: Qt.rgba(1, 1, 1, 0.12)
        border.width: 1

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#90000000"
            shadowBlur: 0.5
            shadowVerticalOffset: 4
        }

        x: {
            if (!root.targetPos || !root.targetItem) return 0;
            var targetCenterX = root.targetPos.x + (root.targetItem.width / 2);
            var idealX = targetCenterX - (width / 2);
            return Math.max(8, Math.min(root.width - width - 8, idealX));
        }

        y: {
            if (!root.targetPos || !root.targetItem) return 0;
            var idealY = root.targetPos.y - height - 6;
            if (idealY < 4) {
                return root.targetPos.y + root.targetItem.height + 6;
            }
            return idealY;
        }

        Column {
            id: tipCol
            anchors.centerIn: parent
            spacing: 2

            Text {
                text: root.label
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption
                font.bold: true
                visible: root.label !== ""
                anchors.horizontalCenter: parent.horizontalCenter
            }

            Text {
                text: root.shortcut
                color: Qt.rgba(1, 1, 1, 0.6)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption - 1
                visible: root.shortcut !== ""
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }
}
