// NotesContent.qml — Vista principal de la aplicación de notas
import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets

Item {
    id: root

    signal closeRequested

    focus: true
    Keys.onEscapePressed: {
        if (NotesService.isEditing) {
            NotesService.closeNote();
        } else {
            root.closeRequested();
        }
    }

    // ── Fondo de tarjeta con Glow dinámico y Blur ─────────────────────────
    Rectangle {
        id: bgCard
        anchors.fill: parent
        radius: 20
        color: Qt.hsva(Theme.surface.hsvHue,
                       Math.min(1, Theme.surface.hsvSaturation),
                       Math.min(1, Theme.surface.hsvValue + 0.04),
                       GamemodeService.gamemodeActive ? 1.0 : Theme.panelOpacity)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        border.width: 1

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor:   "#D0000000"
            shadowBlur:    0.85
            shadowVerticalOffset: 12
            shadowHorizontalOffset: 0
        }

        // Rastreador de mouse para el brillo dinámico de fondo
        MouseArea {
            id: globalMouseTracker
            anchors.fill: parent
            hoverEnabled: true
            propagateComposedEvents: true
            acceptedButtons: Qt.NoButton
        }

        Rectangle {
            z: -1
            width: 320; height: 320; radius: 160
            x: globalMouseTracker.mouseX - 160
            y: globalMouseTracker.mouseY - 160
            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.04)
            opacity: globalMouseTracker.containsMouse ? 1 : 0
            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 300 }
            }
            visible: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            layer.enabled: visible && HyprlandConfig.blurEnabled
            layer.effect: MultiEffect {
                blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                blurMax: HyprlandConfig.quickshellBlurMax
                blur: 0.9
            }
        }
    }

    // ── Contenedor recortado ──────────────────────────────────────────────
    ClippingRectangle {
        anchors.fill: parent
        radius: 20
        color: "transparent"

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // ── Barra superior / Header ───────────────────────────────────
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 64

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 22
                    anchors.rightMargin: 20
                    spacing: 14

                    // Menú / Cajón
                    Rectangle {
                        width: 36; height: 36; radius: 10
                        color: menuMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 150 }
                        }

                        Image {
                            anchors.centerIn: parent
                            width: 22; height: 22
                            source: Theme.iconsPath + "menu.svg"
                            sourceSize: Qt.size(22, 22)
                            smooth: true
                            mipmap: true
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: menuMa.containsMouse ? Theme.accent : Theme.text
                            }
                        }

                        MouseArea {
                            id: menuMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: NotesService.refresh()
                        }
                    }

                    // Título de la aplicación
                    Text {
                        text: I18n.t("notes.header.title", "Notas")
                        color: Theme.text
                        font.family: Theme.fontFamilyDisplay
                        font.pixelSize: Theme.fontSizeTitle + 4
                        font.bold: true
                    }

                    Item { Layout.fillWidth: true }

                    // Barra de búsqueda rápida
                    Rectangle {
                        Layout.preferredWidth: Math.min(320, root.width * 0.38)
                        Layout.preferredHeight: 38
                        radius: 12
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.08), 0.5)
                        border.color: searchInput.activeFocus ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 8

                            Image {
                                width: 16; height: 16
                                source: Theme.iconsPath + "search.svg"
                                sourceSize: Qt.size(16, 16)
                                smooth: true
                                mipmap: true
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: searchInput.activeFocus ? Theme.accent : Theme.muted
                                }
                            }

                            TextInput {
                                id: searchInput
                                Layout.fillWidth: true
                                text: NotesService.searchQuery
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeBody
                                color: Theme.text
                                selectByMouse: true
                                selectionColor: Theme.accent
                                selectedTextColor: Theme.surface
                                onTextChanged: NotesService.searchQuery = text

                                Text {
                                    text: I18n.t("notes.search.placeholder", "Buscar notas…")
                                    color: Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeBody
                                    visible: parent.text === "" && !parent.activeFocus
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            // Botón limpiar búsqueda
                            Rectangle {
                                width: 20; height: 20; radius: 10
                                color: "transparent"
                                visible: searchInput.text !== ""
                                Image {
                                    anchors.centerIn: parent
                                    width: 14; height: 14
                                    source: Theme.iconsPath + "close.svg"
                                    sourceSize: Qt.size(14, 14)
                                    smooth: true
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: clearMa.containsMouse ? Theme.text : Theme.muted
                                    }
                                }
                                MouseArea {
                                    id: clearMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        searchInput.text = "";
                                        NotesService.searchQuery = "";
                                    }
                                }
                            }
                        }
                    }

                    // Botón Cerrar ventana
                    Rectangle {
                        width: 36; height: 36; radius: 18
                        color: closeMa.containsMouse ? Qt.rgba(1, 0.2, 0.2, 0.18) : "transparent"
                        border.color: closeMa.containsMouse ? Qt.rgba(1, 0.2, 0.2, 0.4) : "transparent"
                        border.width: 1
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 120 }
                        }

                        Image {
                            anchors.centerIn: parent
                            width: 18; height: 18
                            source: Theme.iconsPath + "close.svg"
                            sourceSize: Qt.size(18, 18)
                            smooth: true
                            mipmap: true
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: closeMa.containsMouse ? "#ff5555" : Theme.muted
                            }
                        }

                        MouseArea {
                            id: closeMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.closeRequested()
                        }
                    }
                }

                // Línea separadora sutil del header
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                }
            }

            // ── Contenedor central (Grid de notas o Editor) ───────────────
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // Vista de cuadrícula de notas
                Item {
                    id: gridContainer
                    anchors.fill: parent
                    visible: !NotesService.isEditing

                    // Estado vacío
                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 12
                        visible: NotesService.filteredNotes.length === 0 && !NotesService.loading

                        Image {
                            Layout.alignment: Qt.AlignHCenter
                            width: 48; height: 48
                            source: Theme.iconsPath + "sticky-note-2.svg"
                            sourceSize: Qt.size(48, 48)
                            smooth: true
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.muted
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: NotesService.searchQuery === ""
                                ? I18n.t("notes.empty.title", "No tenés notas todavía")
                                : I18n.t("notes.empty.search", "No se encontraron notas con esa búsqueda")
                            color: Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeBody + 1
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: I18n.t("notes.empty.subtitle", "Tocá el botón '+' para crear tu primera nota")
                            color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.6)
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            visible: NotesService.searchQuery === ""
                        }
                    }

                    // Cuadrícula dinámica de notas
                    GridView {
                        id: notesGrid
                        anchors.fill: parent
                        anchors.margins: 18
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        readonly property int cols: Math.max(2, Math.min(NotesConfig.cardsPerRow || 3, Math.floor(width / 260)))
                        cellWidth: Math.floor(width / cols)
                        cellHeight: 330

                        model: NotesService.filteredNotes

                        delegate: NoteCard {
                            width: notesGrid.cellWidth - 14
                            height: notesGrid.cellHeight - 14
                            noteData: modelData
                            onClicked: NotesService.openNote(modelData)
                            onDeleteRequested: NotesService.deleteNote(modelData.slug)
                            onPinToggled: NotesService.togglePin(modelData)
                        }
                    }

                    // FAB con morfismo interactivo
                    MorphingFab {
                        id: fab
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 24
                        z: 10
                        onTextNoteRequested: NotesService.createNote("text")
                        onListNoteRequested: NotesService.createNote("list")
                    }
                }

                // Modal / Vista de edición
                NoteEditorModal {
                    id: editorModal
                    anchors.fill: parent
                    visible: NotesService.isEditing
                    noteData: NotesService.activeNote
                    onCloseRequested: NotesService.closeNote()
                    onSaveRequested: (data, cb) => NotesService.saveNote(data, cb)
                    onDeleteRequested: (slug) => NotesService.deleteNote(slug)
                    onPasteImageRequested: (slug, cb) => NotesService.pasteImage(slug, cb)
                }
            }
        }
    }
}
