import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property bool active: false
    property int slotOffset: -1
    property bool isSelected: false
    property bool highContrast: false
    property int badgeSize: 20
    property int badgeRadius: 5
    property real rowSpacing: 0
    property bool useAccentOnSelect: false

    readonly property bool _animEnabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
    readonly property string _labelText: slotOffset === 9 ? "0" : (slotOffset >= 0 ? String(slotOffset + 1) : "")
    readonly property color _fgColor: (isSelected && highContrast)
        ? Theme.textOn(Theme.accent)
        : (isSelected && useAccentOnSelect ? Theme.accent : Theme.text)

    property real animProgress: active ? 1.0 : 0.0

    Behavior on animProgress {
        enabled: root._animEnabled
        SpringAnimation {
            spring: 10.0
            damping: 0.65
            mass: 1.0
            epsilon: 0.005
        }
    }

    visible: animProgress > 0.002 || pill.opacity > 0.002
    width: Math.max(0, animProgress * badgeSize)
    height: badgeSize
    Layout.preferredWidth: Math.max(0, animProgress * badgeSize)
    Layout.preferredHeight: badgeSize
    Layout.alignment: Qt.AlignVCenter
    Layout.leftMargin: (rowSpacing > 0) ? Math.min(0, -rowSpacing * Math.max(0, 1.0 - animProgress)) : 0

    Rectangle {
        id: pill
        anchors.centerIn: parent
        width: root.badgeSize
        height: root.badgeSize
        radius: root.badgeRadius
        transformOrigin: Item.Center
        scale: 0.65 + 0.35 * root.animProgress
        opacity: root.active ? 1.0 : 0.0

        color: (root.isSelected && root.highContrast)
            ? Qt.rgba(Theme.textOn(Theme.accent).r, Theme.textOn(Theme.accent).g, Theme.textOn(Theme.accent).b, 0.22)
            : Theme.tint(Theme.text, 0.12)
        border.width: 1
        border.color: (root.isSelected && root.highContrast)
            ? Qt.rgba(Theme.textOn(Theme.accent).r, Theme.textOn(Theme.accent).g, Theme.textOn(Theme.accent).b, 0.35)
            : Theme.tint(Theme.text, 0.18)

        Behavior on opacity {
            enabled: root._animEnabled
            NumberAnimation {
                duration: 150
                easing.type: Easing.OutCubic
            }
        }

        Text {
            anchors.centerIn: parent
            text: root._labelText
            color: root._fgColor
            font {
                pixelSize: Theme.fontSizeCaption
                family: Theme.fontFamilyMonospace
                bold: true
            }
        }
    }
}
