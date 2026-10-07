// NotesContent.qml — Vista principal de la aplicación de notas
import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets
import "PreviewLogic.js" as PreviewLogic

Item {
    id: root

    signal closeRequested

    property bool _morphTransitioning: false
    property string activeMorphSlug: ""
    property var morphingNoteData: null
    property bool isCardMorph: false
    property var _cardRegistry: ({})
    property string keyboardSelectedSlug: ""
    property bool keyboardNavActive: false

    readonly property color cardBaseColor: Qt.hsva(Theme.surface.hsvHue,
                                                  Math.min(1, Theme.surface.hsvSaturation),
                                                  Math.min(1, Theme.surface.hsvValue + 0.03),
                                                  0.55)

    focus: true
    Keys.onPressed: (event) => {
        if (morphContainer.isExpanded || NotesService.isEditing) {
            if (event.key === Qt.Key_Escape) {
                if (editorModal.blockEditor && editorModal.blockEditor.activeBlockBid !== -1) {
                    editorModal.blockEditor.confirmActiveBlock();
                }
                editorModal.performSave();
                NotesService.flushPendingSave();
                root.closeNoteWithMorph();
                event.accepted = true;
            }
            return;
        }

        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_F) {
            searchInput.forceActiveFocus();
            searchInput.selectAll();
            event.accepted = true;
            return;
        }

        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_N) {
            var origin = fab.mapToItem(clippingRoot, 0, 0, fab.width, fab.height);
            root.createNoteWithMorph("text", origin);
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Escape) {
            root.closeRequested();
            event.accepted = true;
            return;
        }

        // Navegación con teclado en las tarjetas (flechas, Enter y Supr)
        var activeList = undoToast.pendingSlug !== ""
            ? NotesService.filteredNotes.filter(n => (n.slug || n.id) !== undoToast.pendingSlug)
            : NotesService.filteredNotes;

        if (activeList.length > 0 && !searchInput.activeFocus) {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (root.keyboardSelectedSlug !== "") {
                    var noteData = activeList.find(n => (n.slug || n.id) === root.keyboardSelectedSlug);
                    if (noteData) {
                        var originCard = _findCurrentCardPosition(noteData.slug || noteData.id) || { x: width * 0.2, y: height * 0.2, width: width * 0.6, height: height * 0.6, radius: 16 };
                        root.openNoteWithMorph(noteData, originCard);
                        event.accepted = true;
                        return;
                    }
                }
            } else if (event.key === Qt.Key_Delete) {
                if (root.keyboardSelectedSlug !== "") {
                    var toDelete = activeList.find(n => (n.slug || n.id) === root.keyboardSelectedSlug);
                    if (toDelete) {
                        undoToast.showUndo(toDelete.slug || toDelete.id, toDelete);
                        event.accepted = true;
                        return;
                    }
                }
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Left || event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                root.keyboardNavActive = true;
                var curIdx = activeList.findIndex(n => (n.slug || n.id) === root.keyboardSelectedSlug);
                if (curIdx === -1) {
                    curIdx = 0;
                } else if (event.key === Qt.Key_Right) {
                    curIdx = Math.min(activeList.length - 1, curIdx + 1);
                } else if (event.key === Qt.Key_Left) {
                    curIdx = Math.max(0, curIdx - 1);
                } else if (event.key === Qt.Key_Down) {
                    curIdx = Math.min(activeList.length - 1, curIdx + (notesScroll ? notesScroll.cols : 2));
                } else if (event.key === Qt.Key_Up) {
                    curIdx = Math.max(0, curIdx - (notesScroll ? notesScroll.cols : 2));
                }
                if (curIdx >= 0 && curIdx < activeList.length) {
                    root.keyboardSelectedSlug = activeList[curIdx].slug || activeList[curIdx].id;
                }
                event.accepted = true;
                return;
            }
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

    }

    // ── Contenedor recortado ──────────────────────────────────────────────
    ClippingRectangle {
        id: clippingRoot
        anchors.fill: parent
        radius: 20
        color: "transparent"

        ColumnLayout {
            id: homeViewLayout
            anchors.fill: parent
            spacing: 0
            opacity: morphContainer.isExpanded ? 0.0 : 1.0
            visible: opacity > 0.0

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
            }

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

                    // ── Barra de búsqueda rápida (Regla 9 de .instrucciones.md) ──
                    Rectangle {
                        id: searchBox
                        Layout.preferredWidth: Math.min(320, root.width * 0.38)
                        Layout.preferredHeight: 38
                        radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue,
                                       Math.min(1, Theme.surface.hsvSaturation),
                                       Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                        border.color: searchInput.activeFocus
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1

                        Behavior on border.color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 150 }
                        }

                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: 12
                                rightMargin: 6
                            }
                            spacing: 8

                            Image {
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                source: Theme.iconsPath + "search.svg"
                                sourceSize: Qt.size(16, 16)
                                smooth: true
                                mipmap: true
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: searchInput.activeFocus ? Theme.accent : Theme.muted
                                    Behavior on colorizationColor {
                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                        ColorAnimation { duration: 150 }
                                    }
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: I18n.t("notes.search.placeholder", "Buscar notas o tareas (Ctrl+F)...")
                                    color: Theme.muted
                                    font {
                                        pixelSize: Theme.fontSizeBody
                                        family: Theme.fontFamily
                                    }
                                    visible: searchInput.text === "" && !searchInput.activeFocus
                                    elide: Text.ElideRight
                                }

                                TextInput {
                                    id: searchInput
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    text: NotesService.searchQuery
                                    color: Theme.text
                                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                                    selectedTextColor: Theme.text
                                    clip: true
                                    font {
                                        pixelSize: Theme.fontSizeBody
                                        family: Theme.fontFamily
                                    }
                                    selectByMouse: true

                                    cursorDelegate: Component {
                                        Rectangle {
                                            width: 2.5
                                            radius: 1.25
                                            color: Theme.accent
                                        }
                                    }

                                    onTextChanged: NotesService.searchQuery = text

                                    Keys.onEscapePressed: {
                                        if (text !== "") {
                                            text = "";
                                            NotesService.searchQuery = "";
                                        } else {
                                            focus = false;
                                        }
                                    }

                                    // Menú contextual personalizado (Regla 9 .instrucciones.md)
                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.RightButton
                                        onClicked: (mouse) => {
                                            if (mouse.button === Qt.RightButton) {
                                                searchInput.forceActiveFocus();
                                                sharedContextMenu.open(parent);
                                            }
                                        }
                                    }
                                }
                            }

                            // Botón limpiar búsqueda (✕)
                            Rectangle {
                                visible: searchInput.text !== ""
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                radius: 6
                                color: clearHov.hovered
                                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                    : "transparent"
                                HoverHandler { id: clearHov }

                                Image {
                                    anchors.centerIn: parent
                                    width: 14; height: 14
                                    source: Theme.iconsPath + "close.svg"
                                    sourceSize: Qt.size(14, 14)
                                    smooth: true
                                    mipmap: true
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: clearHov.hovered ? Theme.text : Theme.muted
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        searchInput.text = "";
                                        NotesService.searchQuery = "";
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }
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

                    // Cuadrícula dinámica de notas (Masonry por columnas, Fase 9)
                    Flickable {
                        id: notesScroll
                        anchors.fill: parent
                        anchors.margins: 18
                        clip: true
                        contentWidth: width
                        contentHeight: masonryRow.implicitHeight + 40
                        boundsBehavior: Flickable.StopAtBounds
                        enabled: !morphContainer.isVisible && !morphContainer.isExpanded

                        readonly property int cols: Math.max(2, Math.min(NotesConfig.cardsPerRow || 3, Math.floor(width / 260)))
                        readonly property real colWidth: Math.floor((width - (cols - 1) * 14) / cols)

                        Row {
                            id: masonryRow
                            width: parent.width
                            spacing: 14

                            Repeater {
                                id: colRepeater
                                model: notesScroll.cols

                                Column {
                                    id: colContainer
                                    width: notesScroll.colWidth
                                    spacing: 14

                                    readonly property int colIndex: index
                                    readonly property var colNotes: {
                                        var allNotes = undoToast.pendingSlug !== ""
                                            ? NotesService.filteredNotes.filter(n => (n.slug || n.id) !== undoToast.pendingSlug)
                                            : NotesService.filteredNotes;
                                        var distributed = PreviewLogic.distributeToColumns(allNotes, notesScroll.cols);
                                        return distributed[colIndex] || [];
                                    }

                                    Repeater {
                                        id: cardRepeater
                                        model: colContainer.colNotes

                                        NoteCard {
                                            id: cardDelegate
                                            width: colContainer.width
                                            noteData: modelData
                                            isCurrent: root.keyboardNavActive && root.keyboardSelectedSlug !== "" && modelData && ((modelData.slug || modelData.id) === root.keyboardSelectedSlug)
                                            isMorphing: (root.activeMorphSlug !== "" && modelData && (root.activeMorphSlug === (modelData.slug || modelData.id)))
                                            onClicked: (cardItem) => {
                                                root.keyboardNavActive = false;
                                                root.keyboardSelectedSlug = "";
                                                var origin = cardItem.mapToItem(clippingRoot, 0, 0, cardItem.width, cardItem.height);
                                                root.openNoteWithMorph(modelData, origin);
                                            }
                                            onDeleteRequested: undoToast.showUndo(modelData.slug, modelData)
                                            onPinToggled: NotesService.togglePin(modelData)

                                            Component.onCompleted: {
                                                var s = modelData ? (modelData.slug || modelData.id) : "";
                                                if (s) root._cardRegistry[s] = cardDelegate;
                                            }
                                            Component.onDestruction: {
                                                var s = modelData ? (modelData.slug || modelData.id) : "";
                                                if (s && root._cardRegistry[s] === cardDelegate) {
                                                    delete root._cardRegistry[s];
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Catcher para cerrar el FAB al tocar fuera cuando está expandido
                    MouseArea {
                        anchors.fill: parent
                        visible: fab.expanded
                        z: 9
                        onClicked: fab.expanded = false
                    }

                    // FAB con morfismo interactivo
                    MorphingFab {
                        id: fab
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 24
                        z: 10
                        onTextNoteRequested: {
                            var origin = fab.mapToItem(clippingRoot, 0, 0, fab.width, fab.height);
                            root.createNoteWithMorph("text", origin);
                        }
                        onListNoteRequested: {
                            var origin = fab.mapToItem(clippingRoot, 0, 0, fab.width, fab.height);
                            root.createNoteWithMorph("list", origin);
                        }
                    }
                }

                // Menú contextual compartido (Regla 9 .instrucciones.md)
                ContextMenu {
                    id: sharedContextMenu
                }
            }
        }

        // ── Contenedor morfeado con física SpringAnimation ───────────────────
        ClippingRectangle {
            id: morphContainer
            visible: isVisible || isExpanded
            property bool isVisible: false
            property bool isExpanded: false
            property bool springEnabled: false

            property real startX: 0
            property real startY: 0
            property real startW: 100
            property real startH: 100
            property real startRadius: 16
            property color startColor: root.cardBaseColor
            property color startBorderColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            property real startBorderWidth: 1

            readonly property bool isNotePinned: {
                if (NotesService.activeNote && NotesService.activeNote.pinned !== undefined)
                    return !!NotesService.activeNote.pinned;
                if (root.morphingNoteData && root.morphingNoteData.pinned !== undefined)
                    return !!root.morphingNoteData.pinned;
                return false;
            }

            x: isExpanded ? 0 : startX
            y: isExpanded ? 0 : startY
            width: isExpanded ? clippingRoot.width : startW
            height: isExpanded ? clippingRoot.height : startH
            radius: isExpanded ? 20 : startRadius

            color: isExpanded ? "transparent" : startColor
            border.color: isExpanded ? "transparent" : startBorderColor
            border.width: isExpanded ? 0 : startBorderWidth

            Behavior on color {
                enabled: morphContainer.springEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 240; easing.type: Easing.OutCubic }
            }
            Behavior on border.color {
                enabled: morphContainer.springEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 240; easing.type: Easing.OutCubic }
            }

            Behavior on x {
                enabled: morphContainer.springEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation { spring: 3.5; damping: 0.38; mass: 0.85; epsilon: 0.25 }
            }
            Behavior on y {
                enabled: morphContainer.springEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation { spring: 3.5; damping: 0.38; mass: 0.85; epsilon: 0.25 }
            }
            Behavior on width {
                enabled: morphContainer.springEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation { spring: 3.5; damping: 0.38; mass: 0.85; epsilon: 0.25 }
            }
            Behavior on height {
                enabled: morphContainer.springEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                SpringAnimation { spring: 3.5; damping: 0.38; mass: 0.85; epsilon: 0.25 }
            }
            Behavior on radius {
                enabled: morphContainer.springEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }

            // ── Instancia única de NoteCard para continuidad 1:1 en el morfismo ──
            NoteCard {
                id: cardContentClone
                anchors.fill: parent
                visible: opacity > 0.0 && root.isCardMorph
                opacity: morphContainer.isExpanded ? 0.0 : 1.0
                noteData: NotesService.activeNote || NotesService.getNote(root.activeMorphSlug) || root.morphingNoteData
                isMorphing: false
                enabled: false

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                }
            }

            NoteEditorModal {
                id: editorModal
                anchors.fill: parent
                isExpanded: morphContainer.isExpanded
                noteData: NotesService.activeNote
                opacity: morphContainer.isExpanded ? 1.0 : 0.0
                visible: opacity > 0.0

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                onCloseRequested: root.closeNoteWithMorph()
                onSaveRequested: (data, cb) => NotesService.saveNote(data, cb)
                onDeleteRequested: (slug) => {
                    var cs = NotesService._canonSlug(slug);
                    var note = NotesService.getNote(cs) || NotesService.activeNote;
                    NotesService._deletingSlugs[cs] = true;
                    root.closeNoteWithMorph();
                    undoToast.showUndo(cs, note);
                }
                onPasteImageRequested: (slug, cb) => NotesService.pasteImage(slug, cb)
            }
        }

        // ── Toast flotante de Deshacer borrado ───────────────────────────────
        Rectangle {
            id: undoToast
            property string pendingSlug: ""
            property var pendingNoteData: null
            property bool active: false

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24
            z: 1000

            width: Math.min(360, parent.width - 32)
            height: 48
            radius: 12
            color: Qt.hsva(Theme.surface.hsvHue,
                           Math.min(1, Theme.surface.hsvSaturation),
                           Math.min(1, Theme.surface.hsvValue + 0.04),
                           0.75)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
            border.width: 1

            opacity: active ? 1.0 : 0.0
            visible: opacity > 0.0

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#80000000"
                shadowBlur: 0.6
                shadowVerticalOffset: 6
            }

            Timer {
                id: undoTimer
                interval: 5000
                repeat: false
                onTriggered: undoToast.commitDelete()
            }

            function showUndo(slug, noteData) {
                if (active && pendingSlug) {
                    commitDelete();
                }
                var cs = NotesService._canonSlug(slug);
                pendingSlug = cs;
                pendingNoteData = noteData;
                active = true;
                NotesService._deletingSlugs[cs] = true;
                for (var k in NotesService._notesDict) {
                    if (NotesService._canonSlug(k) === cs) {
                        NotesService._deletingSlugs[k] = true;
                    }
                }
                NotesService._rebuildNotes();
                undoTimer.restart();
            }

            function commitDelete() {
                if (!active || !pendingSlug) return;
                var s = pendingSlug;
                pendingSlug = "";
                pendingNoteData = null;
                active = false;
                undoTimer.stop();
                if (s) {
                    NotesService.deleteNote(s);
                }
            }

            function undo() {
                if (!active) return;
                undoTimer.stop();
                var s = pendingSlug;
                pendingSlug = "";
                pendingNoteData = null;
                active = false;
                if (s) {
                    delete NotesService._deletingSlugs[s];
                    for (var k in NotesService._deletingSlugs) {
                        if (NotesService._canonSlug(k) === s) {
                            delete NotesService._deletingSlugs[k];
                        }
                    }
                    NotesService._rebuildNotes();
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 12
                spacing: 12

                Image {
                    width: 18
                    height: 18
                    source: Theme.iconsPath + "delete.svg"
                    sourceSize: Qt.size(18, 18)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: "#ff5555"
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("notes.toast.deleted", "Nota eliminada")
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody
                    elide: Text.ElideRight
                }

                // Botón Deshacer
                Rectangle {
                    width: undoBtnContent.implicitWidth + 18
                    height: 30
                    radius: 8
                    color: undoBtnMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.25) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.15)
                    border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                    border.width: 1

                    RowLayout {
                        id: undoBtnContent
                        anchors.centerIn: parent
                        spacing: 4

                        Image {
                            width: 14
                            height: 14
                            source: Theme.iconsPath + "undo.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.accent
                            }
                        }

                        Text {
                            text: I18n.t("notes.toast.undo", "Deshacer")
                            color: Theme.accent
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeBody - 1
                            font.bold: true
                        }
                    }

                    MouseArea {
                        id: undoBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: undoToast.undo()
                    }
                }

                // Botón descartar / cerrar toast
                Rectangle {
                    width: 26
                    height: 26
                    radius: 6
                    color: dismissMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        color: Theme.muted
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    MouseArea {
                        id: dismissMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: undoToast.commitDelete()
                    }
                }
            }
        }
    }

    // ── Funciones de animación y ciclo de vida de morfismo ──────────────────
    function openNoteWithMorph(noteData, origin) {
        if (!noteData) return;
        undoToast.commitDelete();
        if (NotesService.debug) console.log("[NotesContent - morph] Abriendo nota con morfismo:", noteData.slug || noteData.title);
        var orig = origin || {
            x: width * 0.2,
            y: height * 0.2,
            width: width * 0.6,
            height: height * 0.6,
            radius: 16
        };

        root._morphTransitioning = true;
        root.keyboardNavActive = false;
        root.keyboardSelectedSlug = "";
        root.isCardMorph = true;
        root.activeMorphSlug = noteData.slug || noteData.id || "";
        root.morphingNoteData = noteData;

        morphContainer.springEnabled = false;
        morphContainer.isExpanded = false;
        morphContainer.startX = orig.x;
        morphContainer.startY = orig.y;
        morphContainer.startW = orig.width;
        morphContainer.startH = orig.height;
        morphContainer.startRadius = orig.radius !== undefined ? orig.radius : 16;
        morphContainer.startColor = root.cardBaseColor;
        morphContainer.startBorderColor = (noteData && noteData.pinned)
            ? Theme.accent
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08);
        morphContainer.startBorderWidth = (noteData && noteData.pinned) ? 1.5 : 1;
        morphContainer.isVisible = true;

        NotesService.openNote(noteData);

        Qt.callLater(function() {
            morphContainer.springEnabled = true;
            morphContainer.isExpanded = true;
            root._morphTransitioning = false;
        });
    }

    function createNoteWithMorph(type, origin) {
        undoToast.commitDelete();
        if (NotesService.debug) console.log("[NotesContent - morph] Creando nota con morfismo tipo:", type);
        var orig = origin || {
            x: fab.x,
            y: fab.y,
            width: fab.width,
            height: fab.height,
            radius: fab.radius
        };

        root._morphTransitioning = true;
        root.isCardMorph = false;
        root.activeMorphSlug = "";
        root.morphingNoteData = null;

        morphContainer.springEnabled = false;
        morphContainer.isExpanded = false;
        morphContainer.startX = orig.x;
        morphContainer.startY = orig.y;
        morphContainer.startW = orig.width;
        morphContainer.startH = orig.height;
        morphContainer.startRadius = orig.radius !== undefined ? orig.radius : 16;
        morphContainer.startColor = Theme.primary;
        morphContainer.startBorderColor = "transparent";
        morphContainer.startBorderWidth = 0;
        morphContainer.isVisible = true;

        NotesService.createNote(type);

        Qt.callLater(function() {
            morphContainer.springEnabled = true;
            morphContainer.isExpanded = true;
            root._morphTransitioning = false;
        });
    }

    function closeNoteWithMorph() {
        if (NotesService.debug) console.log("[NotesContent - morph] Cerrando nota con contracción de morfismo");
        root.keyboardNavActive = false;
        root.keyboardSelectedSlug = "";
        var curSlug = root.activeMorphSlug || (editorModal.loadedSlug || "");
        var canonSlug = NotesService._canonSlug(curSlug);
        if (editorModal.blockEditor && editorModal.blockEditor.activeBlockBid !== -1) {
            editorModal.blockEditor.confirmActiveBlock();
        }
        if (!NotesService._deletingSlugs[canonSlug]) {
            editorModal.performSave();
            NotesService.flushPendingSave();
        }

        // Actualizar la posición destino del cierre con la posición ACTUAL de la card
        // en el grid (puede haber cambiado si la lista se reordenó al abrir la nota)
        if (root.activeMorphSlug !== "") {
            var foundPos = _findCurrentCardPosition(root.activeMorphSlug);
            if (foundPos) {
                morphContainer.startX = foundPos.x;
                morphContainer.startY = foundPos.y;
                morphContainer.startW = foundPos.width;
                morphContainer.startH = foundPos.height;
            }
        }

        if (!morphContainer.isExpanded) {
            morphContainer.isVisible = false;
            morphContainer.springEnabled = false;
            root.activeMorphSlug = "";
            root.morphingNoteData = null;
            root.isCardMorph = false;
            NotesService.closeNote();
            return;
        }

        morphContainer.isExpanded = false;
        settleCloseTimer.restart();
    }

    // Busca la posición actual de la card con el slug dado en las columnas de masonry
    // Retorna { x, y, width, height } relativo a clippingRoot, o null si no se encuentra.
    function _findCurrentCardPosition(slug) {
        if (!slug) return null;
        var card = root._cardRegistry[slug];
        if (card) {
            var mapped = card.mapToItem(clippingRoot, 0, 0, card.width, card.height);
            if (NotesService.debug) console.log("[NotesContent] Posición actual de card", slug, "→", mapped.x, mapped.y, mapped.width, mapped.height);
            return mapped;
        }
        if (NotesService.debug) console.log("[NotesContent] No se encontró card para slug:", slug, "— usando posición guardada");
        return null;
    }


    Timer {
        id: settleCloseTimer
        interval: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 340 : 10
        repeat: false
        onTriggered: {
            if (NotesService.debug) console.log("[NotesContent - morph] Contracción completada, restaurando vista de tarjetas");
            morphContainer.isVisible = false;
            morphContainer.springEnabled = false;
            root.activeMorphSlug = "";
            root.morphingNoteData = null;
            root.isCardMorph = false;
            NotesService.closeNote();
        }
    }

    Connections {
        target: NotesService
        function onIsEditingChanged() {
            if (root._morphTransitioning) return;
            if (NotesService.isEditing && !morphContainer.isExpanded) {
                root.openNoteWithMorph(NotesService.activeNote, null);
            } else if (!NotesService.isEditing && morphContainer.isExpanded) {
                root.closeNoteWithMorph();
            }
        }
    }

    Component.onDestruction: {
        undoToast.commitDelete();
    }
}
