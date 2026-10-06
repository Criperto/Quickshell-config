// NoteCard.qml — Tarjeta de nota diseñada según la maqueta de Figma
import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

Rectangle {
    id: root

    property var noteData: null

    signal clicked
    signal deleteRequested
    signal pinToggled

    readonly property bool isHovered: cardMa.containsMouse || pinMa.containsMouse || delMa.containsMouse

    radius: 16
    color: root.isHovered
        ? Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.08), 0.72)
        : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 0.55)

    border.color: root.noteData && root.noteData.pinned
        ? Theme.accent
        : (root.isHovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08))
    border.width: root.noteData && root.noteData.pinned ? 1.5 : 1

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 140 }
    }
    Behavior on border.color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 140 }
    }

    MouseArea {
        id: cardMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            console.log("[NoteCard] Clic para abrir tarjeta:", root.noteData ? (root.noteData.slug || root.noteData.title) : "sin datos");
            root.clicked();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 0

        // ── Encabezado de la tarjeta (Título y Subtítulo) ────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: root.noteData ? (root.noteData.title || "Sin título") : ""
                    color: Theme.text
                    font.family: Theme.fontFamilyDisplay
                    font.pixelSize: Theme.fontSizeTitle - 1
                    font.bold: true
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Text {
                    Layout.fillWidth: true
                    text: root.noteData ? (root.noteData.subtitle || "") : ""
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.8)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody - 1
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    visible: text !== ""
                }
            }

            // Botón Fijar / Pin
            Rectangle {
                width: 28; height: 28; radius: 14
                color: pinMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : "transparent"
                visible: (root.noteData && root.noteData.pinned) || root.isHovered

                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 140 }
                }

                Image {
                    anchors.centerIn: parent
                    width: 14; height: 14
                    source: Theme.iconsPath + "push-pin.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: pinMa.containsMouse ? Theme.accent : (root.noteData && root.noteData.pinned ? Theme.accent : Theme.muted)
                        Behavior on colorizationColor {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 140 }
                        }
                    }
                }

                MouseArea {
                    id: pinMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (mouse) => {
                        mouse.accepted = true;
                        console.log("[NoteCard] Clic en fijar/desfijar para:", root.noteData ? root.noteData.slug : "sin datos");
                        root.pinToggled();
                    }
                }
            }
        }

        // Espaciador superior
        Item { Layout.preferredHeight: 10 }

        // ── Cuerpo de la tarjeta: Preview Markdown e Imágenes ─────────────
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            ColumnLayout {
                anchors.fill: parent
                spacing: 8

                // Si contiene imágenes en assets, previsualizar la primera
                Image {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(110, parent.height * 0.55)
                    visible: root.noteData && root.noteData.assets && root.noteData.assets.length > 0
                    fillMode: Image.PreserveAspectCrop
                    source: (root.noteData && root.noteData.assets && root.noteData.assets.length > 0)
                        ? "file://" + root.noteData.baseFolder + "/assets/" + root.noteData.assets[0]
                        : ""
                    sourceSize: Qt.size(240, 110)
                    mipmap: true
                    smooth: true

                    layer.enabled: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: Rectangle {
                            width: 240; height: 110; radius: 8
                        }
                    }
                }

                // Texto formateado en Markdown
                Text {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    text: root.noteData ? (root.noteData.preview || "") : ""
                    textFormat: Text.MarkdownText
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.85)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                    maximumLineCount: root.noteData && root.noteData.assets && root.noteData.assets.length > 0 ? 3 : 6
                }
            }
        }

        // Espaciador medio
        Item { Layout.preferredHeight: 10 }

        // ── Línea divisoria sutil ─────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }

        Item { Layout.preferredHeight: 10 }

        // ── Información del archivo (Footer) ──────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: root.noteData ? (root.noteData.fileName || "") : ""
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody - 1
                    font.bold: true
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: root.noteData ? (root.noteData.created || root.noteData.modified || "") : ""
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall - 1
                    elide: Text.ElideRight
                }
            }

            // Botón eliminar tarjeta
            Rectangle {
                width: 28; height: 28; radius: 14
                color: delMa.containsMouse ? Qt.rgba(1, 0.2, 0.2, 0.22) : "transparent"
                visible: root.isHovered

                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 140 }
                }

                Image {
                    anchors.centerIn: parent
                    width: 14; height: 14
                    source: Theme.iconsPath + "delete.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: delMa.containsMouse ? "#ff5555" : Theme.muted
                        Behavior on colorizationColor {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 140 }
                        }
                    }
                }

                MouseArea {
                    id: delMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (mouse) => {
                        mouse.accepted = true;
                        console.log("[NoteCard] Clic en borrar tarjeta para:", root.noteData ? root.noteData.slug : "sin datos");
                        root.deleteRequested();
                    }
                }
            }
        }
    }
}
