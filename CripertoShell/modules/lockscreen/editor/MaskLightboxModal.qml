import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import CripertoShell 1.0
import ".."
import "controls"

Item {
    id: root

    required property var stateRef
    visible: root.stateRef ? root.stateRef.maskLightboxVisible : false
    anchors.fill: parent
    z: 10000

    property string bgMode: "checker" // "checker" | "dark" | "light"

    function close() {
        if (root.stateRef) {
            root.stateRef.closeMaskLightbox()
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.visible
        onActivated: root.close()
    }

    // 1. Fondo Oscuro (Scrim) con Cierre al Clic
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.78)

        opacity: root.visible ? 1.0 : 0.0
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.close()
        }
    }

    // 2. Ventana Modal de Previsualización
    Rectangle {
        id: modalBox
        anchors.centerIn: parent
        width: Math.min(1080, Math.max(340, Math.round(root.width * 0.84)))
        height: Math.min(760, Math.max(300, Math.round(root.height * 0.84)))
        radius: 14
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.97)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
        border.width: 1
        clip: true

        scale: root.visible ? 1.0 : 0.94
        opacity: root.visible ? 1.0 : 0.0
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        // Evitar que los clics dentro de la tarjeta se propaguen al scrim exterior
        MouseArea {
            anchors.fill: parent
            onClicked: {}
        }

        ClippingRectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 13
            color: "transparent"
            clip: true

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Barra Superior / Encabezado
                Rectangle {
                    Layout.fillWidth: true
                    height: 48
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.02, 0.85)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 12
                    spacing: 12

                    // Icono y Título
                    RowLayout {
                        spacing: 8
                        Layout.fillWidth: true

                        Text {
                            text: "🔍"
                            font.pixelSize: 14
                        }

                        ColumnLayout {
                            spacing: 1
                            Layout.fillWidth: true

                            Text {
                                text: I18n.t("lockscreen.editor.lightbox.title", "Detailed Cutout Preview")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            }

                            Text {
                                text: (root.stateRef && root.stateRef.maskLightboxTitle) ? root.stateRef.maskLightboxTitle : I18n.t("lockscreen.editor.lightbox.depth_mask", "Depth mask")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 9 }
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }

                    // Selector de Fondo (Tablero / Oscuro / Claro)
                    RowLayout {
                        spacing: 4

                        Text {
                            text: I18n.t("lockscreen.editor.lightbox.bg_label", "Bg:")
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 9 }
                            Layout.rightMargin: 4
                        }

                        Repeater {
                            model: [
                                { id: "checker", label: I18n.t("lockscreen.editor.lightbox.checker", "Checker") },
                                { id: "dark", label: I18n.t("lockscreen.editor.lightbox.dark", "Dark") },
                                { id: "light", label: I18n.t("lockscreen.editor.lightbox.light", "Light") }
                            ]

                            delegate: Rectangle {
                                id: bgBtn
                                required property var modelData
                                width: btnTxt.implicitWidth + 14
                                height: 24
                                radius: 5
                                readonly property bool isAct: root.bgMode === modelData.id
                                color: isAct
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                    : (bgBtnMa.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : "transparent")
                                border.color: isAct ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                border.width: 1

                                Text {
                                    id: btnTxt
                                    anchors.centerIn: parent
                                    text: bgBtn.modelData.label
                                    color: bgBtn.isAct ? Theme.accent : Theme.text
                                    font { family: Theme.fontFamily; pixelSize: 9; bold: bgBtn.isAct }
                                }

                                MouseArea {
                                    id: bgBtnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.bgMode = bgBtn.modelData.id
                                }
                            }
                        }
                    }

                    // Botón de Cierre
                    Rectangle {
                        width: 28
                        height: 28
                        radius: 6
                        color: closeMa.containsMouse ? Qt.rgba(1, 0.2, 0.2, 0.25) : "transparent"
                        border.color: closeMa.containsMouse ? Theme.danger : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            color: closeMa.containsMouse ? Theme.danger : Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                        }

                        MouseArea {
                            id: closeMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.close()
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            }

            // Área de Visualización Central de la Imagen
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                // Fondo según modo seleccionado
                Rectangle {
                    anchors.fill: parent
                    visible: root.bgMode === "dark"
                    color: "#111114"
                }

                Rectangle {
                    anchors.fill: parent
                    visible: root.bgMode === "light"
                    color: "#f2f2f6"
                }

                CheckerboardCanvas {
                    id: checkerCanvas
                    anchors.fill: parent
                    visible: root.bgMode === "checker"
                    renderTarget: Canvas.FramebufferObject
                    cellSize: 16
                    lightColor: "#1c1c22"
                    darkColor: "#282832"
                }

                // Imagen de la Máscara Recortada
                Image {
                    id: previewImg
                    anchors.fill: parent
                    anchors.margins: 14
                    source: (root.stateRef && root.stateRef.maskLightboxUrl) ? root.stateRef.maskLightboxUrl : ""
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    asynchronous: true
                    cache: false
                    sourceSize: Qt.size(1280, 720)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            }

            // Barra Inferior / Pie de Página
            Rectangle {
                Layout.fillWidth: true
                height: 32
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.02, 0.85)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16

                    Text {
                        text: (previewImg.status === Image.Ready && previewImg.implicitWidth > 0)
                            ? (previewImg.implicitWidth + " × " + previewImg.implicitHeight + " px")
                            : I18n.t("lockscreen.editor.lightbox.loading", "Loading cutout...")
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: I18n.t("lockscreen.editor.lightbox.close_hint", "Click outside or press Esc to close")
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 9 }
                    }
                }
            }
            }
        }
    }
}
