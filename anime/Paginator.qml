// Paginator.qml — Controles de página (◀ Página N ▶) con físicas interactivas premium.
//
// Rediseñado con:
//   • Botones de página y de envío con Spring Physics (escala reactiva con Easing.OutBack).
//   • Bordes reactivos e inputs suavizados.
//   • Unificación de radios y colores con la estética de kitchen-sink-v2.qml.

import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

RowLayout {
    id: root
    spacing: 12
    Layout.alignment: Qt.AlignHCenter

    property bool editing: false

    function _goTo(n) {
        const target = Math.max(1, parseInt(n, 10) || 1)
        BooruService.makeRequest(BooruService.currentTags, target)
        editing = false
    }

    component PageBtn: Rectangle {
        id: pbtn
        property alias source: pbIcon.source
        property bool enabledBtn: true
        property color iconColor: Theme.text
        signal clicked()

        implicitWidth:  32
        implicitHeight: 32
        radius: 9
        opacity: enabledBtn ? 1 : 0.35
        color: pbMa.pressed
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
            : pbHov.hovered && enabledBtn
              ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
              : "transparent"
        
        // Spring Scale en el botón
        scale: pbMa.pressed ? 0.90 : (pbHov.hovered && enabledBtn ? 1.12 : 1.0)

        Behavior on color   {
            enabled: !GamemodeService.gamemodeActive
             ColorAnimation { duration: 100 } }
        Behavior on opacity {
            enabled: !GamemodeService.gamemodeActive
             NumberAnimation { duration: 120 } }
        Behavior on scale   {
            enabled: !GamemodeService.gamemodeActive
             NumberAnimation { duration: 220; easing.type: Easing.OutBack } }

        HoverHandler { id: pbHov }

        Image {
            id: pbIcon
            anchors.centerIn: parent
            sourceSize.width: 16; sourceSize.height: 16
            width: 16; height: 16
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: pbtn.enabledBtn ? pbtn.iconColor : Theme.muted
            }
        }

        MouseArea {
            id: pbMa
            anchors.fill: parent
            cursorShape: pbtn.enabledBtn ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: pbtn.enabledBtn
            onClicked: pbtn.clicked()
        }
    }

    PageBtn {
        source: Theme.iconsPath + "chevron-left.svg"
        enabledBtn: BooruService.currentPage > 1 && !BooruService.loading
        onClicked: BooruService.makeRequest(BooruService.currentTags, BooruService.currentPage - 1)
    }

    // ── Texto / Input ─────────────────────────────────────────────────────────
    Item {
        Layout.preferredWidth: Math.max(96, contentRow.implicitWidth)
        Layout.preferredHeight: 32

        // Modo lectura: texto clickable
        Text {
            id: pageLabel
            anchors.centerIn: parent
            visible: !root.editing
            text: BooruService.loading
                ? I18n.t("common.actions.loading", "Cargando…")
                : I18n.t("anime.paginator.page", "Página") + " " + BooruService.currentPage
            color: labelHov.hovered ? Theme.accent : Theme.text
            Behavior on color {
                enabled: !GamemodeService.gamemodeActive
                 ColorAnimation { duration: 100 } }
            font { pixelSize: 12; bold: true; family: Theme.fontFamily }

            HoverHandler { id: labelHov }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                enabled: !BooruService.loading
                onClicked: {
                    root.editing = true
                    pageInput.text = String(BooruService.currentPage)
                    pageInput.selectAll()
                    pageInput.forceActiveFocus()
                }
            }
        }

        // Modo edición: input numérico + send.
        RowLayout {
            id: contentRow
            anchors.centerIn: parent
            visible: root.editing
            spacing: 6

            Rectangle {
                Layout.preferredWidth: 58
                Layout.preferredHeight: 28
                radius: 8
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                border.color: pageInput.activeFocus
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Behavior on border.color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 150 } }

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
                    id: pageInput
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    horizontalAlignment: TextInput.AlignHCenter
                    color: Theme.text
                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                    selectedTextColor: Theme.text
                    inputMethodHints: Qt.ImhDigitsOnly
                    validator: IntValidator { bottom: 1; top: 9999 }
                    font { pixelSize: 12; bold: true; family: Theme.fontFamily }

                    cursorDelegate: Component {
                        Rectangle {
                            width: 2.5; radius: 1.25
                            color: Theme.accent
                        }
                    }

                    Keys.onReturnPressed: root._goTo(text)
                    Keys.onEnterPressed:  root._goTo(text)
                    Keys.onEscapePressed: root.editing = false
                }
            }

            Rectangle {
                id: sendBtn
                implicitWidth: 28; implicitHeight: 28
                radius: 8
                color: sendMa.pressed
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
                    : sendHov.hovered
                      ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                      : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                
                scale: sendMa.pressed ? 0.90 : (sendHov.hovered ? 1.12 : 1.0)

                Behavior on color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 80 } }
                Behavior on scale {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 220; easing.type: Easing.OutBack } }

                HoverHandler { id: sendHov }

                Image {
                    anchors.centerIn: parent
                    source: Theme.iconsPath + "send.svg"
                    sourceSize.width: 14; sourceSize.height: 14
                    width: 14; height: 14
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.accent
                    }
                }
                MouseArea {
                    id: sendMa
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root._goTo(pageInput.text)
                }
            }
        }
    }

    PageBtn {
        source: Theme.iconsPath + "chevron-right.svg"
        enabledBtn: !BooruService.loading && !BooruService.lastPageWasEmpty
        onClicked: BooruService.makeRequest(BooruService.currentTags, BooruService.currentPage + 1)
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
