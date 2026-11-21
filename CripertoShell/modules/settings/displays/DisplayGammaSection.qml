import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: gammaRoot

    Layout.fillWidth: true
    spacing: 8

    component DisplaySliderBlock: ColumnLayout {
        id: sb
        property string label: ""
        property string valueText: ""
        property real minVal: 0
        property real maxVal: 100
        property real val: 0
        property real defaultVal: -1
        property bool showDefaultTick: false
        signal dragged(real raw)
        signal committed(real raw)

        Layout.fillWidth: true
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: sb.label
                color: Theme.muted
                font.pixelSize: 10
                font.family: Theme.fontFamily
                Layout.fillWidth: true
            }
            Text {
                text: sb.valueText
                color: Theme.accent
                font.pixelSize: 11
                font.bold: true
                font.family: Theme.fontFamily
            }
        }

        Item {
            id: track
            readonly property real norm: (sb.val - sb.minVal) / Math.max(1, sb.maxVal - sb.minVal)
            readonly property real defNorm: (sb.defaultVal - sb.minVal) / Math.max(1, sb.maxVal - sb.minVal)

            Layout.fillWidth: true
            Layout.preferredHeight: 6
            Layout.topMargin: 7
            Layout.bottomMargin: 7
            Layout.leftMargin: 8
            Layout.rightMargin: 8

            Rectangle {
                anchors.fill: parent
                radius: 3
                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
            }

            Rectangle {
                visible: sb.showDefaultTick
                z: 0
                width: 2
                height: 12
                radius: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.4)
                anchors.verticalCenter: parent.verticalCenter
                x: Math.round(track.defNorm * track.width - width / 2)
            }

            Rectangle {
                width: Math.max(height, track.norm * track.width)
                height: parent.height
                radius: 3
                color: Theme.accent
            }

            Rectangle {
                id: thumb
                z: 1
                width: 8
                height: 18
                radius: 4
                anchors.verticalCenter: parent.verticalCenter
                x: track.norm * track.width - 4
                color: Theme.color2
                scale: drag.active ? 1.3 : (hov.hovered ? 1.15 : 1)

                HoverHandler { id: hov }

                DragHandler {
                    id: drag
                    target: null
                    xAxis.enabled: true
                    yAxis.enabled: false
                    onCentroidChanged: {
                        if (!active) return;
                        var nx = Math.max(0, Math.min(track.width, centroid.position.x + thumb.x + 4));
                        sb.dragged(sb.minVal + (nx / track.width) * (sb.maxVal - sb.minVal));
                    }
                    onActiveChanged: {
                        if (!active) {
                            var nx = Math.max(0, Math.min(track.width, centroid.position.x + thumb.x + 4));
                            sb.committed(sb.minVal + (nx / track.width) * (sb.maxVal - sb.minVal));
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    cursorShape: Qt.SizeHorCursor
                }

                Behavior on scale {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 120; easing.type: Easing.OutBack }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    sb.committed(sb.minVal + (mouse.x / track.width) * (sb.maxVal - sb.minVal));
                }
            }
        }
    }

    DisplaySliderBlock {
        label: I18n.t("config.displays.sunset_gamma", "Gamma")
        valueText: DisplaysState.sunsetGamma + "%"
        minVal: 20
        maxVal: 100
        val: DisplaysState.sunsetGamma
        onDragged: (raw) => DisplaysState.updateGammaLive(raw)
        onCommitted: (raw) => DisplaysState.persistGamma(raw)
    }

    DisplaySliderBlock {
        label: I18n.t("config.displays.sunset_temp", "Temperatura de Color")
        valueText: DisplaysState.sunsetTemp === 6600 ? I18n.t("config.displays.sunset_temp_identity", "Por defecto") : DisplaysState.sunsetTemp + " K"
        minVal: 1000
        maxVal: 10000
        val: DisplaysState.sunsetTemp
        defaultVal: 6600
        showDefaultTick: true
        onDragged: (raw) => DisplaysState.updateTempLive(raw)
        onCommitted: (raw) => DisplaysState.persistTemp(raw)
    }
}
