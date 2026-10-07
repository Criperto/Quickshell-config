// MorphingFab.qml — Botón de acción flotante estilo Google Keep con morfismo SpringAnimation
import "."
import quickshell 1.0
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

ClippingRectangle {
    id: root

    signal textNoteRequested()
    signal listNoteRequested()

    property bool expanded: false

    // Ancho dinámico basado en las opciones de texto (+ márgenes e íconos)
    readonly property real dynamicExpandedWidth: {
        var maxTextWidth = Math.max(listText.implicitWidth, textText.implicitWidth);
        return Math.max(116, Math.ceil(maxTextWidth + 72));
    }

    // Dimensiones cuadradas con esquinas redondeadas (squircle)
    width: expanded ? dynamicExpandedWidth : 56
    height: expanded ? 160 : 56
    radius: expanded ? 18 : 16

    // Mismo color de fondo sin efecto de hover
    color: Theme.primary

    clip: true

    readonly property color contentColor: Theme.textOn(Theme.primary)

    Behavior on width {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation {
            spring: 3.2
            damping: 0.42
            mass: 1.0
            epsilon: 0.25
        }
    }

    Behavior on height {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation {
            spring: 3.2
            damping: 0.42
            mass: 1.0
            epsilon: 0.25
        }
    }

    Behavior on radius {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation {
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    // ── Opciones al expandirse: Lista y Texto (estilo Google Keep) ─────────
    ColumnLayout {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 16
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 8

        opacity: root.expanded ? 1.0 : 0.0
        visible: opacity > 0.0

        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation {
                duration: 140
            }
        }

        // Opción 1: Lista (check-box)
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 40

            RowLayout {
                anchors.fill: parent
                spacing: 12

                Image {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    source: Theme.iconsPath + "check-box.svg"
                    sourceSize: Qt.size(24, 24)
                    smooth: true
                    mipmap: true
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: root.contentColor
                    }
                }

                Text {
                    id: listText
                    Layout.fillWidth: true
                    text: I18n.t("notes.fab.checklist", "Lista")
                    color: root.contentColor
                    font.family: Theme.fontFamilyDisplay
                    font.pixelSize: Theme.fontSizeTitle - 1
                    font.bold: true
                    elide: Text.ElideRight
                }
            }

            MouseArea {
                id: listMa
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (NotesService.debug) console.log("[MorphingFab] Creando nota de lista (checklist)");
                    root.expanded = false;
                    root.listNoteRequested();
                }
            }
        }

        // Opción 2: Texto (text-fields)
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 40

            RowLayout {
                anchors.fill: parent
                spacing: 12

                Image {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    source: Theme.iconsPath + "text-fields.svg"
                    sourceSize: Qt.size(24, 24)
                    smooth: true
                    mipmap: true
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: root.contentColor
                    }
                }

                Text {
                    id: textText
                    Layout.fillWidth: true
                    text: I18n.t("notes.fab.text", "Texto")
                    color: root.contentColor
                    font.family: Theme.fontFamilyDisplay
                    font.pixelSize: Theme.fontSizeTitle - 1
                    font.bold: true
                    elide: Text.ElideRight
                }
            }

            MouseArea {
                id: textMa
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (NotesService.debug) console.log("[MorphingFab] Creando nota de texto estándar");
                    root.expanded = false;
                    root.textNoteRequested();
                }
            }
        }
    }

    // ── Botón con ícono '+' en reposo / rotado a '✕' al expandirse ────────
    // En reposo ocupa todo el botón (56x56); al expandirse se ubica en la esquina inferior derecha
    Item {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 56
        height: 56

        Image {
            anchors.centerIn: parent
            width: 24
            height: 24
            source: Theme.iconsPath + "add.svg"
            sourceSize: Qt.size(24, 24)
            smooth: true
            mipmap: true

            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: root.contentColor
            }

            // Gira a 45 grados ÚNICAMENTE cuando está expandido (nunca en hover)
            rotation: root.expanded ? 45 : 0

            Behavior on rotation {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation {
                    duration: 200
                    easing.type: Easing.OutCubic
                }
            }
        }

        MouseArea {
            id: fabBtnMa
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.expanded = !root.expanded;
                if (NotesService.debug) console.log("[MorphingFab] Estado del botón FAB expandido:", root.expanded);
            }
        }
    }
}
