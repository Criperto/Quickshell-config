import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../controls"

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 10

    SectionDivider { label: I18n.t("lockscreen.editor.notif.icon_role_sec", "Notification Media Source") }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: [
                { id: "appIcon", label: I18n.t("lockscreen.editor.notif.role_app", "App Icon") },
                { id: "image",   label: I18n.t("lockscreen.editor.notif.role_image", "Notification Image") }
            ]
            delegate: Rectangle {
                required property var modelData
                readonly property bool isCur: (root.stateRef ? (root.stateRef.notifImageRole || "appIcon") : "appIcon") === modelData.id
                Layout.fillWidth: true
                height: 28
                radius: 6
                color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Text {
                    anchors.centerIn: parent
                    text: modelData.label
                    color: parent.isCur ? Theme.surface : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 10; bold: parent.isCur }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.notifImageRole = modelData.id
                    }
                }
            }
        }
    }

    KitchenSinkSlider {
        label: I18n.t("lockscreen.editor.shape.corners", "Corner Radius")
        propertyKey: "radiusUniform"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.radiusUniform : 10
        from: 0; to: 100; stepSize: 1; decimals: 0; suffix: " px"
        onValueModified: val => { if (root.stateRef) root.stateRef.radiusUniform = val }
    }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.notif.hide_when_empty_img", "Hide when image is missing")
        checked: root.stateRef ? root.stateRef.hideWhenEmpty : false
        onToggled: val => {
            if (root.stateRef) root.stateRef.hideWhenEmpty = val
        }
    }
}
