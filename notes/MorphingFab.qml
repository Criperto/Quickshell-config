// MorphingFab.qml — Botón de acción flotante estilo Google Keep con morfismo SpringAnimation
import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

Rectangle {
    id: root

    signal textNoteRequested()
    signal listNoteRequested()

    property bool expanded: false

    // Dimensiones cuadradas con esquinas redondeadas (squircle)
    width: expanded ? 148 : 56
    height: expanded ? 168 : 56
    radius: expanded ? 18 : 16

    // Mismo color de fondo en estado reposo y expandido
    color: (fabBtnMa.containsMouse && !root.expanded) ? Qt.lighter(Theme.primary, 1.08) : Theme.primary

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

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation {
            duration: 140
        }
    }

    // Sombra suave del FAB
    RectangularShadow {
        anchors.fill: root
        radius: root.radius
        blur: root.expanded ? 18 : 10
        spread: 0.08
        color: Qt.rgba(0, 0, 0, 0.4)
        z: -1
    }

    // ── Opciones al expandirse: Lista y Texto (estilo Google Keep) ─────────
    ColumnLayout {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 12
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 4

        opacity: root.expanded ? 1.0 : 0.0
        visible: opacity > 0.0

        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation {
                duration: 140
            }
        }

        // Opción 1: Lista (check-box)
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            radius: 12
            color: listMa.containsMouse ? Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.12) : "transparent"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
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
                    Layout.fillWidth: true
                    text: I18n.t("notes.fab.checklist", "Lista")
                    color: root.contentColor
                    font.family: Theme.fontFamilyDisplay
                    font.pixelSize: Theme.fontSizeBody + 2
                    font.bold: true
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

        // Opción 2: Texto (text-fields)
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            radius: 12
            color: textMa.containsMouse ? Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.12) : "transparent"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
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
                    Layout.fillWidth: true
                    text: I18n.t("notes.fab.text", "Texto")
                    color: root.contentColor
                    font.family: Theme.fontFamilyDisplay
                    font.pixelSize: Theme.fontSizeBody + 2
                    font.bold: true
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
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded
        }
    }
}
