import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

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
    property string inputError: ""
    signal openFxBuilderRequested(string propertyKey)

    // Expresiones Dinámicas (LockExpressionEngine)
    property bool allowExpressions: true
    property string propertyKey: ""
    property var stateRef: null
    readonly property string currentExpression: (stateRef && propertyKey !== "" && typeof stateRef.getPropertyExpression === "function") ? (stateRef.getPropertyExpression(propertyKey) || "") : ""
    readonly property bool hasExpression: currentExpression !== ""

    function commitDirectInput(txt) {
        var raw = txt.trim()
        var clean = raw.replace(slRoot.suffix.trim(), "").trim()

        if (clean === "") {
            if (slRoot.hasExpression && slRoot.stateRef && slRoot.propertyKey !== "" && typeof slRoot.stateRef.setPropertyExpression === "function") {
                slRoot.stateRef.setPropertyExpression(slRoot.propertyKey, "")
            }
            slRoot.inputError = ""
            slRoot.isEditing = false
            return
        }

        var check = LockExpressionEngine.validateExpression(clean, "number")
        if (!check.valid) {
            slRoot.inputError = check.error || I18n.t("lockscreen.expr.invalid_expr", "Invalid expression")
            return
        }
        slRoot.inputError = ""

        if (check.isExpression || LockExpressionEngine.isExpression(clean)) {
            if (slRoot.stateRef && slRoot.propertyKey !== "" && typeof slRoot.stateRef.setPropertyExpression === "function") {
                slRoot.stateRef.setPropertyExpression(slRoot.propertyKey, clean)
            }
            var fallback = LockExpressionEngine.getDefaultFallback(clean, slRoot.value)
            if (typeof fallback === "number" && isFinite(fallback)) {
                slRoot.valueModified(Number(fallback.toFixed(slRoot.effDecimals > 0 ? slRoot.effDecimals : 2)))
            }
            slRoot.isEditing = false
            return
        }

        if (LockExpressionEngine.isMathExpr(clean)) {
            if (slRoot.hasExpression && slRoot.stateRef && slRoot.propertyKey !== "" && typeof slRoot.stateRef.setPropertyExpression === "function") {
                slRoot.stateRef.setPropertyExpression(slRoot.propertyKey, "")
            }
            var calcVal = LockExpressionEngine.evalMath(clean, slRoot.value, slRoot.from, slRoot.to)
            if (slRoot.stepSize > 0) {
                calcVal = Math.round(calcVal / slRoot.stepSize) * slRoot.stepSize
            }
            calcVal = Math.max(slRoot.from, Math.min(slRoot.to, calcVal))
            slRoot.valueModified(Number(calcVal.toFixed(slRoot.effDecimals > 0 ? slRoot.effDecimals : 2)))
            slRoot.isEditing = false
            return
        }

        var n = parseFloat(clean)
        if (!isNaN(n) && isFinite(n)) {
            if (slRoot.hasExpression && slRoot.stateRef && slRoot.propertyKey !== "" && typeof slRoot.stateRef.setPropertyExpression === "function") {
                slRoot.stateRef.setPropertyExpression(slRoot.propertyKey, "")
            }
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
            Layout.fillWidth: !slRoot.isEditing
            elide: Text.ElideRight
            visible: !slRoot.isEditing || slRoot.label === ""
        }

        Item {
            Layout.fillWidth: slRoot.isEditing
            implicitWidth: slRoot.isEditing ? 120 : valDisplayRow.implicitWidth
            implicitHeight: 20

            RowLayout {
                id: valDisplayRow
                visible: !slRoot.isEditing
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5

                // Badge [Mixed] en multi-selección con valores distintos
                Rectangle {
                    id: mixedBadge
                    visible: Boolean(slRoot.propertyKey !== "" && slRoot.stateRef && typeof slRoot.stateRef.isFieldMixed === "function" && slRoot.stateRef.isFieldMixed(slRoot.propertyKey))
                    implicitWidth: mixedBadgeText.implicitWidth + 8
                    implicitHeight: 16
                    radius: 4
                    color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.20)
                    border.color: Theme.warning
                    border.width: 1

                    Text {
                        id: mixedBadgeText
                        anchors.centerIn: parent
                        text: I18n.t("lockscreen.editor.mixed_badge", "Mixed")
                        color: Theme.warning
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }
                }

                // Badge [fx] clickable para abrir Studio [fx]
                Rectangle {
                    id: fxBadge
                    visible: slRoot.allowExpressions && slRoot.propertyKey !== "" && slRoot.stateRef !== null
                    implicitWidth: fxBadgeText.implicitWidth + 8
                    implicitHeight: 16
                    radius: 4
                    color: slRoot.hasExpression
                        ? (fxBadgeHover.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18))
                        : (fxBadgeHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                    border.color: slRoot.hasExpression
                        ? Theme.accent
                        : (fxBadgeHover.hovered ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14))
                    border.width: 1

                    Text {
                        id: fxBadgeText
                        anchors.centerIn: parent
                        text: "fx"
                        color: (slRoot.hasExpression || fxBadgeHover.hovered) ? Theme.accent : Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }

                    HoverHandler { id: fxBadgeHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            mouse.accepted = true
                            slRoot.openFxBuilderRequested(slRoot.propertyKey)
                            if (slRoot.stateRef && typeof slRoot.stateRef.openFxBuilder === "function") {
                                slRoot.stateRef.openFxBuilder(slRoot.propertyKey, slRoot.label, "number")
                            }
                        }
                    }
                }

                Item {
                    implicitWidth: valText.implicitWidth
                    implicitHeight: valText.implicitHeight

                    Text {
                        id: valText
                        anchors.centerIn: parent
                        text: (slRoot.effDecimals > 0 ? slRoot.value.toFixed(slRoot.effDecimals) : Math.round(slRoot.value)) + slRoot.suffix
                        color: valHover.hovered && slRoot.editable ? Qt.lighter(Theme.accent, 1.25) : Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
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
                            if (slRoot.hasExpression) {
                                inlineInput.text = slRoot.currentExpression
                            } else {
                                inlineInput.text = (slRoot.effDecimals > 0 ? slRoot.value.toFixed(slRoot.effDecimals) : Math.round(slRoot.value)).toString()
                            }
                            inlineInput.forceActiveFocus()
                            inlineInput.selectAll()
                        }
                    }
                }
            }

            // Tooltip flotante con la fórmula activa o error de sintaxis
            Rectangle {
                id: fxTooltip
                visible: (slRoot.inputError !== "" && slRoot.isEditing) || ((fxBadgeHover.hovered || (valHover.hovered && slRoot.hasExpression)) && !slRoot.isEditing)
                z: 200
                anchors.bottom: valDisplayRow.top
                anchors.bottomMargin: 4
                anchors.right: valDisplayRow.right
                implicitWidth: fxTooltipText.implicitWidth + 12
                implicitHeight: 20
                radius: 4
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue * 0.9, 0.96)
                border.color: slRoot.inputError !== "" ? Theme.danger : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                border.width: 1

                Text {
                    id: fxTooltipText
                    anchors.centerIn: parent
                    text: slRoot.inputError !== "" ? slRoot.inputError : (slRoot.hasExpression ? ("fx: " + slRoot.currentExpression) : I18n.t("lockscreen.expr.open_studio", "Open Studio [fx]"))
                    color: slRoot.inputError !== "" ? Theme.danger : Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                }
            }

            Loader {
                id: sliderContextMenuLoader
                active: false
                sourceComponent: ContextMenu {
                    onVisibleChanged: {
                        if (!visible && !inlineInput.activeFocus && slRoot.isEditing) {
                            slRoot.commitDirectInput(inlineInput.text)
                        }
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                visible: slRoot.isEditing
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.95)
                border.color: slRoot.inputError !== "" ? Theme.danger : Theme.accent
                border.width: 1
                radius: 4

                TextInput {
                    id: inlineInput
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                    horizontalAlignment: TextInput.AlignLeft
                    verticalAlignment: TextInput.AlignVCenter
                    selectByMouse: true
                    clip: true
                    CustomTextCursor {}

                    onTextEdited: {
                        if (slRoot.inputError !== "") slRoot.inputError = ""
                    }
                    onAccepted: slRoot.commitDirectInput(text)
                    onActiveFocusChanged: {
                        if (!activeFocus && slRoot.isEditing) {
                            if (sliderContextMenuLoader.item && sliderContextMenuLoader.item.visible) return
                            if (slRoot.inputError !== "") {
                                slRoot.inputError = ""
                                slRoot.isEditing = false
                            } else {
                                slRoot.commitDirectInput(text)
                            }
                        }
                    }
                    Keys.onEscapePressed: {
                        slRoot.inputError = ""
                        slRoot.isEditing = false
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                inlineInput.forceActiveFocus()
                                sliderContextMenuLoader.active = true
                                if (sliderContextMenuLoader.item) {
                                    sliderContextMenuLoader.item.open(inlineInput)
                                }
                            }
                        }
                    }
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
                        if (slRoot.hasExpression && slRoot.stateRef && slRoot.propertyKey !== "" && typeof slRoot.stateRef.setPropertyExpression === "function") {
                            slRoot.stateRef.setPropertyExpression(slRoot.propertyKey, "")
                        }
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
                    if (slRoot.hasExpression && slRoot.stateRef && slRoot.propertyKey !== "" && typeof slRoot.stateRef.setPropertyExpression === "function") {
                        slRoot.stateRef.setPropertyExpression(slRoot.propertyKey, "")
                    }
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
