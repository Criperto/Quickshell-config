// SearchInput.qml — Input de tags con popover de sugerencias autocompletadas.
//
// Rediseñado con:
//   • Esquinas redondeadas (radius: 10) y borde reactivo de alta fidelidad.
//   • Popover de sugerencias con sombra flotante y chips elásticos.
//   • Botón de búsqueda con Spring Physics táctil (Easing.OutBack).

import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

Item {
    id: root
    implicitHeight: 40
    Layout.fillWidth: true

    readonly property TextInput inputField: tagsInput

    signal submitted(string text)

    function focusInput() {
        tagsInput.forceActiveFocus()
    }

    function _lastWord(s) {
        const m = s.match(/(\S+)$/)
        return m ? m[1] : ""
    }

    function _replaceLastWord(s, repl) {
        if (/\S+$/.test(s)) return s.replace(/\S+$/, repl) + " "
        return (s + " " + repl + " ").replace(/^\s+/, "")
    }

    // ── Caja del input ────────────────────────────────────────────────────────
    Rectangle {
        id: box
        anchors.fill: parent
        radius: 10
        color: Qt.hsva(Theme.surface.hsvHue,
                       Math.min(1, Theme.surface.hsvSaturation),
                       Math.min(1, Theme.surface.hsvValue + 0.04), 1)
        border.color: tagsInput.activeFocus
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1
        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
             ColorAnimation { duration: 150 } }

        RowLayout {
            anchors {
                fill: parent
                leftMargin: 12
                rightMargin: 4
            }
            spacing: 8

            Image {
                source: Theme.iconsPath + "search.svg"
                sourceSize.width: 14; sourceSize.height: 14
                width: 14; height: 14
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: tagsInput.activeFocus ? Theme.accent : Theme.muted
                    Behavior on colorizationColor {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                         ColorAnimation { duration: 150 } }
                }
            }

            Item {
                Layout.fillWidth: true
                implicitHeight: 20

                Text {
                    visible: tagsInput.text === "" && !tagsInput.activeFocus
                    text: I18n.t("wallpaper_searcher.search.placeholder", "Buscar tags (espacios separan)…")
                    color: Theme.muted
                    anchors.verticalCenter: parent.verticalCenter
                    font { pixelSize: 12; family: Theme.fontFamily }
                }

                TextInput {
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        onClicked: (mouse) => {
                            if (mouse.button === Qt.RightButton) {
                                sharedContextMenu.open(parent)
                            }
                        }
                    }
                    id: tagsInput
                    anchors.fill: parent
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    clip: true
                    font { pixelSize: 12; family: Theme.fontFamily }
                    CustomTextCursor {}

                    onTextChanged: BooruService.triggerTagSearch(root._lastWord(text))

                    Keys.onReturnPressed: {
                        root.submitted(text)
                        BooruService.makeRequest(text, 1)
                        suggBox.dismiss()
                    }
                    Keys.onEnterPressed:  Keys.onReturnPressed(event)

                    Keys.onTabPressed: {
                        if (BooruService.tagSuggestions.length > 0) {
                            const pick = BooruService.tagSuggestions[0].name
                            text = root._replaceLastWord(text, pick)
                            cursorPosition = text.length
                            BooruService.tagSuggestions = []
                            event.accepted = true
                        }
                    }

                    Keys.onEscapePressed: {
                        if (BooruService.tagSuggestions.length > 0) {
                            suggBox.dismiss()
                        } else {
                            event.accepted = false
                        }
                    }

                    Component.onCompleted: {
                        if (BooruService.currentTags !== "") {
                            text = BooruService.currentTags
                            cursorPosition = text.length
                            BooruService.tagSuggestions = []
                        }
                        forceActiveFocus()
                    }
                }
            }

            // Botón clear
            Rectangle {
                visible: tagsInput.text !== ""
                width: 28; height: 28; radius: 8
                color: clearHov.hovered
                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    : "transparent"
                HoverHandler { id: clearHov }

                Image {
                    anchors.centerIn: parent
                    source: Theme.iconsPath + "close.svg"
                    sourceSize.width: 16; sourceSize.height: 16
                    width: 16; height: 16
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: clearHov.hovered ? Theme.text : Theme.muted
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { tagsInput.text = ""; tagsInput.forceActiveFocus() }
                }
            }

            // Botón submit (Spring Bounce en Click)
            Rectangle {
                implicitWidth: 32; implicitHeight: 32; radius: 9
                color: submitMa.pressed
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
                    : submitHov.hovered
                      ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                      : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                
                scale: submitMa.pressed ? 0.92 : 1.0
                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 100 } }
                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 250; easing.type: Easing.OutBack } }

                HoverHandler { id: submitHov }

                Image {
                    anchors.centerIn: parent
                    source: Theme.iconsPath + "send.svg"
                    sourceSize.width: 16; sourceSize.height: 16
                    width: 16; height: 16
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.accent
                    }
                }
                MouseArea {
                    id: submitMa
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.submitted(tagsInput.text)
                        BooruService.makeRequest(tagsInput.text, 1)
                        suggBox.dismiss()
                    }
                }
            }
        }
    }

    // ── Sugerencias (popover con Sombra Flotante) ─────────────────────────────
    Rectangle {
        id: suggBox
        z: 1000
        anchors.top: box.bottom
        anchors.left: box.left
        anchors.topMargin: 6
        width: box.width
        radius: 10
        color: Qt.hsva(Theme.surface.hsvHue,
                       Math.min(1, Theme.surface.hsvSaturation),
                       Math.min(1, Theme.surface.hsvValue + 0.08), 0.98)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1
        visible: opacity > 0.01
        opacity: (BooruService.tagSuggestions.length > 0 && tagsInput.activeFocus) ? 1 : 0
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 150 }
        }

        layer.enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#50000000"
            shadowBlur: 0.5
            shadowVerticalOffset: 6
        }

        function dismiss() { BooruService.tagSuggestions = [] }

        implicitHeight: suggFlow.implicitHeight + 16

        Flow {
            id: suggFlow
            anchors {
                left: parent.left; right: parent.right
                top: parent.top
                margins: 8
            }
            spacing: 6

            Repeater {
                model: BooruService.tagSuggestions
                delegate: Rectangle {
                    required property var modelData
                    implicitWidth: suggText.implicitWidth + 16
                    implicitHeight: 22
                    radius: 11
                    color: suggHov.hovered
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.08)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                    border.width: 1
                    
                    scale: suggHov.hovered ? 1.04 : 1.0

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                         ColorAnimation { duration: 100 } }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                         NumberAnimation { duration: 150; easing.type: Easing.OutBack } }

                    HoverHandler { id: suggHov }

                    Text {
                        id: suggText
                        anchors.centerIn: parent
                        text: modelData.name + (modelData.count > 0 ? "  " + modelData.count : "")
                        color: Theme.accent
                        font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.inputField.text = root._replaceLastWord(root.inputField.text, modelData.name)
                            root.inputField.cursorPosition = root.inputField.text.length
                            BooruService.tagSuggestions = []
                            root.inputField.forceActiveFocus()
                        }
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
