// MorphingFab.qml — Botón de acción flotante interactivo con morfismo SpringAnimation
import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

Item {
    id: root

    signal textNoteRequested()
    signal listNoteRequested()

    property bool expanded: false

    width: fabCard.width
    height: fabCard.height

    // ── Catcher para cerrar al hacer clic afuera cuando está expandido ────
    Item {
        id: dismissLayer
        x: root.parent ? -root.x : 0
        y: root.parent ? -root.y : 0
        width: root.parent ? root.parent.width : 0
        height: root.parent ? root.parent.height : 0
        visible: root.expanded
        z: -1

        MouseArea {
            anchors.fill: parent
            onClicked: root.expanded = false
        }
    }

    // ── Contenedor principal del FAB con morfismo SpringAnimation ──────────
    Rectangle {
        id: fabCard
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        width: root.expanded ? 196 : 52
        height: root.expanded ? 142 : 52
        radius: root.expanded ? 18 : 26

        color: root.expanded
            ? Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 0.96)
            : (fabMa.containsMouse ? Qt.lighter(Theme.primary, 1.1) : Theme.primary)

        border.color: root.expanded
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
            : Qt.rgba(255, 255, 255, 0.18)
        border.width: 1

        clip: true

        Behavior on width {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring: 8.0
                damping: 0.88
                mass: 0.45
                epsilon: 0.25
            }
        }

        Behavior on height {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring: 8.0
                damping: 0.88
                mass: 0.45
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

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation {
                duration: 160
            }
        }

        // ── Sombra y elevación del botón ──────────────────────────────────
        RectangularShadow {
            anchors.fill: fabCard
            radius: fabCard.radius
            blur: root.expanded ? 16 : 10
            spread: 0.1
            color: root.expanded
                ? Qt.rgba(0, 0, 0, 0.45)
                : Qt.hsva(Theme.primary.hsvHue, Theme.primary.hsvSaturation, Theme.primary.hsvValue, 0.4)
            z: -1
        }

        // ── Estado colapsado: Ícono '+' ───────────────────────────────────
        Item {
            id: collapsedContent
            anchors.fill: parent
            opacity: root.expanded ? 0.0 : 1.0
            visible: opacity > 0.0

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation {
                    duration: 140
                }
            }

            Image {
                anchors.centerIn: parent
                width: 24
                height: 24
                source: Theme.iconsPath + "add.svg"
                sourceSize: Qt.size(24, 24)

                // Rotación sutil al hacer hover
                rotation: fabMa.containsMouse ? 45 : 0
                Behavior on rotation {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutBack
                    }
                }
            }

            MouseArea {
                id: fabMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.expanded = true
            }
        }

        // ── Estado expandido: Menú interactivo ────────────────────────────
        Item {
            id: expandedContent
            anchors.fill: parent
            opacity: root.expanded ? 1.0 : 0.0
            visible: opacity > 0.0

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation {
                    duration: 160
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 4

                // Cabecera compacta con título y cerrar
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        text: I18n.t("notes.fab.create_new", "Nueva nota")
                        color: Theme.muted
                        font.family: Theme.fontFamilyDisplay
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                    }

                    Rectangle {
                        width: 24
                        height: 24
                        radius: 12
                        color: closeBtnMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            source: Theme.iconsPath + "close.svg"
                            sourceSize: Qt.size(14, 14)
                        }

                        MouseArea {
                            id: closeBtnMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.expanded = false
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                }

                // Opción 1: Lista de tareas
                Rectangle {
                    id: listOption
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 10
                    color: listMa.containsMouse ? Qt.hsva(Theme.primary.hsvHue, Theme.primary.hsvSaturation, Theme.primary.hsvValue, 0.15) : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        Rectangle {
                            width: 28
                            height: 28
                            radius: 7
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)

                            Image {
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                source: Theme.iconsPath + "checklist.svg"
                                sourceSize: Qt.size(16, 16)
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: I18n.t("notes.fab.checklist", "Lista de tareas")
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeBody - 1
                                font.bold: true
                            }

                            Text {
                                text: I18n.t("notes.fab.checklist_desc", "Checklist interactivo")
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeCaption
                            }
                        }
                    }

                    MouseArea {
                        id: listMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.expanded = false;
                            root.listNoteRequested();
                        }
                    }
                }

                // Opción 2: Nota de texto
                Rectangle {
                    id: textOption
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 10
                    color: textMa.containsMouse ? Qt.hsva(Theme.primary.hsvHue, Theme.primary.hsvSaturation, Theme.primary.hsvValue, 0.15) : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        Rectangle {
                            width: 28
                            height: 28
                            radius: 7
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)

                            Image {
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                source: Theme.iconsPath + "text-fields.svg"
                                sourceSize: Qt.size(16, 16)
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: I18n.t("notes.fab.text", "Nota de texto")
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeBody - 1
                                font.bold: true
                            }

                            Text {
                                text: I18n.t("notes.fab.text_desc", "Markdown enriquecido")
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeCaption
                            }
                        }
                    }

                    MouseArea {
                        id: textMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.expanded = false;
                            root.textNoteRequested();
                        }
                    }
                }
            }
        }
    }
}
