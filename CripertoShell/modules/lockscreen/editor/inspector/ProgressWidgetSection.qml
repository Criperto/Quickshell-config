import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../controls"

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 10

    SectionDivider { label: I18n.t("lockscreen.editor.wsec.visual_style", "Visual Style") }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: [
                { id: "bar", label: I18n.t("lockscreen.editor.wsec.linear_bar", "Linear Bar") },
                { id: "ring", label: I18n.t("lockscreen.editor.wsec.circ_ring", "Circular Ring") }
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

    SectionDivider { label: I18n.t("lockscreen.editor.wsec.data_source", "Data Source") }

    Flow {
        Layout.fillWidth: true
        spacing: 5

        Repeater {
            model: [
                { id: "mediaProgress", label: I18n.t("lockscreen.editor.wsec.src_audio", "Audio") },
                { id: "battery",       label: I18n.t("lockscreen.editor.wsec.src_battery", "Battery") },
                { id: "cpuUsage",      label: I18n.t("lockscreen.editor.wsec.src_cpu", "CPU %") },
                { id: "ramUsage",      label: I18n.t("lockscreen.editor.wsec.src_ram", "RAM %") },
                { id: "dayProgress",   label: I18n.t("lockscreen.editor.wsec.src_day", "Day") },
                { id: "volume",        label: I18n.t("lockscreen.editor.wsec.src_vol", "Volume") },
                { id: "custom",        label: I18n.t("lockscreen.editor.wsec.src_expr", "Expression") }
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
        label: I18n.t("lockscreen.editor.wsec.thickness", "Thickness")
        propertyKey: "progressThickness"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.progressThickness : 8
        from: 2; to: 40; stepSize: 1; decimals: 0; suffix: " px"
        onValueModified: val => {
            if (root.stateRef) root.stateRef.progressThickness = val
        }
    }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.wsec.show_pct", "Show percentage (%)")
        checked: root.stateRef ? root.stateRef.progressShowLabel : true
        onToggled: val => {
            if (root.stateRef) root.stateRef.progressShowLabel = val
        }
    }

    // Acceso rápido a expresión [fx] para progressValue
    Rectangle {
        readonly property string curProgExpr: (root.stateRef && typeof root.stateRef.getPropertyExpression === "function") ? (root.stateRef.getPropertyExpression("progressValue") || "") : ""
        readonly property bool hasProgExpr: curProgExpr !== ""
        Layout.fillWidth: true
        height: 28
        radius: 6
        color: hasProgExpr
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
            : (progFxHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.09) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04))
        border.color: hasProgExpr ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1
        HoverHandler { id: progFxHov }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 6
            Text {
                text: "fx"
                color: Theme.accent
                font { family: "monospace"; pixelSize: 10; bold: true }
            }
            Text {
                Layout.fillWidth: true
                text: parent.parent.hasProgExpr ? parent.parent.curProgExpr : I18n.t("lockscreen.editor.dyn.p_progVal", "Progress Value")
                color: parent.parent.hasProgExpr ? Theme.text : Theme.muted
                font { family: parent.parent.hasProgExpr ? "monospace" : Theme.fontFamily; pixelSize: 10 }
                elide: Text.ElideRight
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.stateRef && typeof root.stateRef.openFxBuilder === "function") {
                    root.stateRef.openFxBuilder("progressValue", I18n.t("lockscreen.editor.dyn.p_progVal", "Progress Value"), "number")
                }
            }
        }
    }
}
