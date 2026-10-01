import QtQuick
import QtQuick.Layouts
import quickshell 1.0

ColumnLayout {
    id: slRoot
    property string label: ""
    property real value: 0
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property int decimals: 0
    property string suffix: ""
    property var customTrackGradient: null
    property color thumbCustomColor: Theme.color2
    signal valueModified(real val)

    property bool editable: true
    property bool isEditing: false

    function commitDirectInput(txt) {
        var clean = txt.replace(slRoot.suffix, "").trim()
        var n = parseFloat(clean)
        if (!isNaN(n) && isFinite(n)) {
            if (slRoot.stepSize > 0) {
                n = Math.round(n / slRoot.stepSize) * slRoot.stepSize
            }
            n = Math.max(slRoot.from, n)
            slRoot.valueModified(Number(n.toFixed(slRoot.effDecimals > 0 ? slRoot.effDecimals : 2)))
        }
        slRoot.isEditing = false
    }

    readonly property int effDecimals: (decimals > 0 ? decimals : (stepSize < 1 ? 2 : 0))
    readonly property real normVal: (to > from) ? Math.max(0, Math.min(1, (value - from) / (to - from))) : 0
    readonly property bool isBidirectional: from < 0 && to > 0
    readonly property real zeroNorm: isBidirectional ? ((-from) / (to - from)) : 0.0
    readonly property real fillLeft: isBidirectional ? Math.min(zeroNorm, normVal) : 0.0
    readonly property real fillRight: isBidirectional ? Math.max(zeroNorm, normVal) : normVal

    Layout.fillWidth: true
    spacing: 4

    RowLayout {
        Layout.fillWidth: true
        Text {
            text: slRoot.label
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            Layout.fillWidth: true
        }

        Item {
            implicitWidth: slRoot.isEditing ? 64 : valText.implicitWidth
            implicitHeight: 20

            Text {
                id: valText
                visible: !slRoot.isEditing
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: (slRoot.effDecimals > 0 ? slRoot.value.toFixed(slRoot.effDecimals) : Math.round(slRoot.value)) + slRoot.suffix
                color: valHover.hovered && slRoot.editable ? Qt.lighter(Theme.accent, 1.25) : Theme.accent
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            }

            ContextMenu {
                id: sliderContextMenu
            }

            Connections {
                target: sliderContextMenu
                function onVisibleChanged() {
                    if (!sliderContextMenu.visible && !inlineInput.activeFocus && slRoot.isEditing) {
                        slRoot.commitDirectInput(inlineInput.text)
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                visible: slRoot.isEditing
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.95)
                border.color: Theme.accent
                border.width: 1
                radius: 4

                TextInput {
                    id: inlineInput
                    anchors.fill: parent
                    anchors.margins: 2
                    color: Theme.text
                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                    selectedTextColor: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                    horizontalAlignment: TextInput.AlignRight
                    verticalAlignment: TextInput.AlignVCenter
                    selectByMouse: true
                    clip: true

                    cursorDelegate: Component {
                        Rectangle {
                            width: 2
                            radius: 1
                            color: Theme.accent
                        }
                    }

                    onAccepted: slRoot.commitDirectInput(text)
                    onActiveFocusChanged: {
                        if (!activeFocus && slRoot.isEditing) {
                            if (sliderContextMenu.visible) return
                            slRoot.commitDirectInput(text)
                        }
                    }
                    Keys.onEscapePressed: slRoot.isEditing = false

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                inlineInput.forceActiveFocus()
                                sliderContextMenu.open(inlineInput)
                            }
                        }
                    }
                }
            }

            HoverHandler {
                id: valHover
                enabled: slRoot.editable && !slRoot.isEditing
            }

            MouseArea {
                anchors.fill: parent
                enabled: slRoot.editable && !slRoot.isEditing
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    slRoot.isEditing = true
                    inlineInput.text = (slRoot.effDecimals > 0 ? slRoot.value.toFixed(slRoot.effDecimals) : Math.round(slRoot.value)).toString()
                    inlineInput.forceActiveFocus()
                    inlineInput.selectAll()
                }
            }
        }
    }

    Item {
        id: sliderTrack
        Layout.fillWidth: true
        Layout.preferredHeight: 8
        Layout.topMargin: 6
        Layout.bottomMargin: 6

        Rectangle {
            anchors.fill: parent
            radius: 4
            color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
            gradient: slRoot.customTrackGradient
        }

        Rectangle {
            visible: slRoot.customTrackGradient === null && (slRoot.fillRight > slRoot.fillLeft)
            x: Math.round(slRoot.fillLeft * sliderTrack.width)
            width: Math.max(0, Math.round((slRoot.fillRight - slRoot.fillLeft) * sliderTrack.width))
            height: parent.height
            radius: 4
            color: Theme.accent
        }

        // Marca central de origen cero para sliders bidireccionales (- y +)
        Rectangle {
            visible: slRoot.isBidirectional
            x: Math.round(slRoot.zeroNorm * sliderTrack.width) - 1
            width: 2
            height: parent.height + 4
            anchors.verticalCenter: parent.verticalCenter
            radius: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
        }

        // Thumb con scale elástico en hover/arrastre, libre de lag en X
        Rectangle {
            id: thumb
            z: 1
            width: 10; height: 18; radius: 5
            anchors.verticalCenter: parent.verticalCenter
            x: Math.round(slRoot.normVal * Math.max(0, sliderTrack.width - 10))
            color: slRoot.thumbCustomColor
            scale: thumbDrag.active ? 1.3 : (hThumb.hovered ? 1.15 : 1.0)
            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 120; easing.type: Easing.OutBack }
            }

            HoverHandler { id: hThumb }
            DragHandler {
                id: thumbDrag
                target: null
                xAxis.enabled: true
                yAxis.enabled: false
                onCentroidChanged: {
                    if (active && sliderTrack.width > 10) {
                        var nx = Math.max(0, Math.min(sliderTrack.width - 10, centroid.position.x + thumb.x))
                        var frac = nx / (sliderTrack.width - 10)
                        var raw = slRoot.from + frac * (slRoot.to - slRoot.from)
                        if (slRoot.stepSize > 0) {
                            raw = Math.round(raw / slRoot.stepSize) * slRoot.stepSize
                        }
                        slRoot.valueModified(raw)
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (sliderTrack.width > 10) {
                    var frac = Math.max(0, Math.min(1, (mouse.x - 5) / (sliderTrack.width - 10)))
                    var raw = slRoot.from + frac * (slRoot.to - slRoot.from)
                    if (slRoot.stepSize > 0) {
                        raw = Math.round(raw / slRoot.stepSize) * slRoot.stepSize
                    }
                    slRoot.valueModified(raw)
                }
            }
        }
    }
}
