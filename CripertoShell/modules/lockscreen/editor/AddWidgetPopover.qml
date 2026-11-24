import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes
import CripertoShell 1.0
import ".."
import "./controls"

Item {
    id: root

    required property var stateRef
    property Item anchorPanel: null
    property real screenWidth: 1920
    property real screenHeight: 1080

    property string searchQuery: ""
    property string selectedCategory: "all"

    readonly property bool isOpen: !!(stateRef && stateRef.addWidgetPopoverOpen && stateRef.hudVisible)
    visible: isOpen
    z: 9500
    anchors.fill: parent

    onIsOpenChanged: {
        if (isOpen) {
            searchQuery = ""
        }
    }

    readonly property var categories: [
        { id: "all",      label: I18n.t("lockscreen.editor.cat_all", "Todos") },
        { id: "clock",    label: I18n.t("lockscreen.editor.cat_clock", "Reloj") },
        { id: "info",     label: I18n.t("lockscreen.editor.cat_info", "Texto y Clima") },
        { id: "shapes",   label: I18n.t("lockscreen.editor.cat_shapes", "Formas y Recorte") },
        { id: "security", label: I18n.t("lockscreen.editor.cat_security", "Seguridad") },
        { id: "media",    label: I18n.t("lockscreen.editor.cat_media", "Multimedia") }
    ]

    readonly property var allTemplates: [
        // Reloj
        { category: "clock", name: "Reloj 24h", type: "clock", timeFormat: 0, previewText: Qt.formatDateTime(new Date(), "hh:mm"), previewSub: "24h Estándar", previewFontBold: true },
        { category: "clock", name: "Reloj Segundos", type: "clock", timeFormat: 1, previewText: Qt.formatDateTime(new Date(), "hh:mm:ss"), previewSub: "Segundero", previewFontBold: true },
        { category: "clock", name: "Reloj 12h", type: "clock", timeFormat: 2, previewText: Qt.formatDateTime(new Date(), "hh:mm AP"), previewSub: "Formato AM/PM", previewFontBold: true },
        { category: "clock", name: "Solo Horas", type: "clock", timeFormat: 3, previewText: Qt.formatDateTime(new Date(), "hh"), previewSub: "Horas", previewFontBold: true },
        { category: "clock", name: "Solo Minutos", type: "clock", timeFormat: 4, previewText: Qt.formatDateTime(new Date(), "mm"), previewSub: "Minutos", previewFontBold: true },
        { category: "clock", name: "Solo Segundos", type: "clock", timeFormat: 5, previewText: Qt.formatDateTime(new Date(), "ss"), previewSub: "Segundos", previewFontBold: true },
        { category: "clock", name: "Reloj Vertical", type: "clock", timeFormat: 6, previewText: Qt.formatDateTime(new Date(), "hh") + "\n" + Qt.formatDateTime(new Date(), "mm"), previewSub: "Apilado", previewFontBold: true },
        { category: "clock", name: "Hora (1° Díg.)", type: "clock", timeFormat: 7, previewText: Qt.formatDateTime(new Date(), "hh").padStart(2, "0").charAt(0), previewSub: "Decena Hora", previewFontBold: true },
        { category: "clock", name: "Hora (2° Díg.)", type: "clock", timeFormat: 8, previewText: Qt.formatDateTime(new Date(), "hh").padStart(2, "0").charAt(1), previewSub: "Unidad Hora", previewFontBold: true },
        { category: "clock", name: "Minuto (1° Díg.)", type: "clock", timeFormat: 9, previewText: Qt.formatDateTime(new Date(), "mm").padStart(2, "0").charAt(0), previewSub: "Decena Min.", previewFontBold: true },
        { category: "clock", name: "Minuto (2° Díg.)", type: "clock", timeFormat: 10, previewText: Qt.formatDateTime(new Date(), "mm").padStart(2, "0").charAt(1), previewSub: "Unidad Min.", previewFontBold: true },
        { category: "clock", name: "Reloj 2×2", type: "clock", isCompositeClock2x2: true, previewText: Qt.formatDateTime(new Date(), "hh").padStart(2, "0").split("").join(" ") + "\n" + Qt.formatDateTime(new Date(), "mm").padStart(2, "0").split("").join(" "), previewSub: "Grupo 4 Dígitos", previewFontBold: true },

        // Texto y clima
        { category: "info", name: "Fecha Completa", type: "date", dateFormat: 0, previewText: (I18n.tArr("common.calendar.days_long") && I18n.tArr("common.calendar.days_long")[new Date().getDay()] ? I18n.tArr("common.calendar.days_long")[new Date().getDay()] : "Lunes") + ", " + new Date().getDate(), previewSub: "Día y Número", previewFontBold: false },
        { category: "info", name: "Fecha Numérica", type: "date", dateFormat: 1, previewText: Qt.formatDateTime(new Date(), "dd/MM/yyyy"), previewSub: "D/M/A", previewFontBold: false },
        { category: "info", name: "Texto / Quote", type: "custom_text", customContent: "Quickshell Lockscreen", fontItalic: true, previewText: "Aa", previewSub: "Texto Personalizado", previewFontBold: false },
        { category: "info", name: "Temperatura", type: "weather_temp", baseWidth: 80, baseHeight: 40, baseFontSize: 32, previewText: (typeof WeatherService !== "undefined" && WeatherService.currentTemp !== undefined && !isNaN(WeatherService.currentTemp)) ? Math.round(WeatherService.currentTemp) + "°" : "20°", previewSub: "Clima Actual", previewFontBold: true },
        { category: "info", name: "Icono de Clima", type: "weather_icon", baseWidth: 36, baseHeight: 36, previewIcon: "weather/sunny.svg", previewSub: "Condición", previewFontBold: true },
        { category: "info", name: "Medidor / Progreso", type: "progress_widget", baseWidth: 220, baseHeight: 22, previewIcon: "chart-line.svg", previewSub: "Barra o Anillo", previewFontBold: true },
        { category: "info", name: "Píldora de Estado", type: "status_pill", baseWidth: 136, baseHeight: 32, previewIcon: "activity.svg", previewSub: "Red / BT / Mic", previewFontBold: true },
        { category: "info", name: "Avatar Usuario", type: "user_avatar", baseWidth: 88, baseHeight: 88, previewIcon: "smile.svg", previewSub: "Foto Circular", previewFontBold: true },
        { category: "info", name: "Notificaciones", type: "notif_badge", baseWidth: 72, baseHeight: 34, previewIcon: "notifications.svg", previewSub: "Badge Contador", previewFontBold: true },

        // Formas y recorte
        { category: "shapes", name: "Rectángulo / Card", type: "shape", shapeType: "rectangle", baseWidth: 260, baseHeight: 140, radiusUniform: 16, vectorShapeKind: "rect", previewSub: "Forma 2D", previewFontBold: true },
        { category: "shapes", name: "Círculo / Badge", type: "shape", shapeType: "circle", baseWidth: 160, baseHeight: 160, vectorShapeKind: "circle", previewSub: "Forma 2D", previewFontBold: true },
        { category: "shapes", name: "Triángulo", type: "shape", shapeType: "triangle", baseWidth: 180, baseHeight: 160, polygonSides: 3, polygonRadius: 0.0, vectorShapeKind: "triangle", previewSub: "Vectorial", previewFontBold: true },
        { category: "shapes", name: "Estrella", type: "shape", shapeType: "star", baseWidth: 160, baseHeight: 160, starPoints: 5, starRatio: 0.382, starRadius: 0.0, vectorShapeKind: "star", previewSub: "Vectorial", previewFontBold: true },
        { category: "shapes", name: "Recorte de Fondo", type: "wallpaper_mask", isMask: true, maskModelName: "birefnet-general", maskChoke: 1.5, invertMask: false, previewIcon: "wallpaper.svg", previewSub: "Profundidad IA", previewFontBold: true },

        // Seguridad y energía
        { category: "security", name: "Campo Contraseña", type: "password_input", previewIcon: "lock.svg", previewSub: "Contraseña", previewFontBold: true },
        { category: "security", name: "Botón Enviar", type: "password_submit", iconName: "send.svg", previewIcon: "send.svg", previewSub: "Confirmar", previewFontBold: true },
        { category: "security", name: "Mensaje Estado", type: "auth_feedback", iconName: "alert.svg", previewIcon: "alert.svg", previewSub: "Avisos Auth", previewFontBold: true },
        { category: "security", name: "Apagar", type: "power_shutdown", powerAction: "shutdown", iconName: "shutdown.svg", previewIcon: "shutdown.svg", previewSub: "Energía", previewFontBold: true },
        { category: "security", name: "Reiniciar", type: "power_reboot", powerAction: "reboot", iconName: "reboot.svg", previewIcon: "reboot.svg", previewSub: "Energía", previewFontBold: true },
        { category: "security", name: "Suspender", type: "power_suspend", powerAction: "suspend", iconName: "suspend.svg", previewIcon: "suspend.svg", previewSub: "Energía", previewFontBold: true },
        { category: "security", name: "Cerrar Sesión", type: "power_logout", powerAction: "logout", iconName: "logout.svg", previewIcon: "logout.svg", previewSub: "Energía", previewFontBold: true },

        // Multimedia
        { category: "media", name: "Portada Música", type: "media_art", iconName: "music-note.svg", previewIcon: "music-note.svg", previewSub: "Carátula", previewFontBold: true },
        { category: "media", name: "Título Canción", type: "media_title", baseFontSize: 20, previewText: "Título", previewSub: "MPRIS", previewFontBold: true },
        { category: "media", name: "Artista Canción", type: "media_artist", baseFontSize: 16, previewText: "Artista", previewSub: "MPRIS", previewFontBold: false },
        { category: "media", name: "Posición Audio", type: "media_position", baseFontSize: 16, previewText: "01:15", previewSub: "Progreso", previewFontBold: false },
        { category: "media", name: "Duración Audio", type: "media_duration", baseFontSize: 16, previewText: "03:32", previewSub: "Total", previewFontBold: false },
        { category: "media", name: "Letra Canción", type: "media_lyrics", baseWidth: 320, baseHeight: 42, baseFontSize: 16, previewIcon: "library-music.svg", previewSub: "Letras en vivo", previewFontBold: false },
        { category: "media", name: "Play / Pausa", type: "media_play_pause", mediaAction: "play_pause", iconName: "play.svg", previewIcon: "play.svg", previewSub: "Control Audio", previewFontBold: true },
        { category: "media", name: "Anterior", type: "media_prev", mediaAction: "prev", iconName: "skip-back.svg", previewIcon: "skip-back.svg", previewSub: "Control Audio", previewFontBold: true },
        { category: "media", name: "Siguiente", type: "media_next", mediaAction: "next", iconName: "skip-forward.svg", previewIcon: "skip-forward.svg", previewSub: "Control Audio", previewFontBold: true },
        { category: "media", name: "Aleatorio", type: "media_shuffle", mediaAction: "shuffle", iconName: "shuffle.svg", previewIcon: "shuffle.svg", previewSub: "Control Audio", previewFontBold: true },
        { category: "media", name: "Repetir", type: "media_loop", mediaAction: "loop", iconName: "repeat.svg", previewIcon: "repeat.svg", previewSub: "Control Audio", previewFontBold: true }
    ]

    readonly property var filteredTemplates: {
        var q = (root.searchQuery || "").trim().toLowerCase()
        var cat = root.selectedCategory
        var out = []
        for (var i = 0; i < allTemplates.length; i++) {
            var t = allTemplates[i]
            if (cat !== "all" && t.category !== cat) continue
            if (q !== "" && t.name.toLowerCase().indexOf(q) === -1 && (t.previewSub || "").toLowerCase().indexOf(q) === -1 && t.type.toLowerCase().indexOf(q) === -1) continue
            out.push(t)
        }
        return out
    }

    // Backdrop transparente para cerrar con clic fuera
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: {
            if (root.stateRef) root.stateRef.addWidgetPopoverOpen = false
        }
    }

    Rectangle {
        id: popoverCard
        width: Math.min(340, Math.max(250, root.screenWidth - 40))
        height: Math.min(500, Math.max(260, root.screenHeight - 130))
        x: root.anchorPanel
            ? Math.min(root.screenWidth - width - 16, root.anchorPanel.x + root.anchorPanel.width + 10)
            : 290
        y: root.anchorPanel
            ? Math.max(12, Math.min(root.screenHeight - height - 74, root.anchorPanel.y))
            : 80
        radius: 14
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 0.98)
        border.color: Theme.accent
        border.width: 1

        layer.enabled: root.visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#90000000"
            shadowBlur: 0.75
            shadowVerticalOffset: 8
        }

        // Evitar cierre al hacer clic dentro del popover
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.accepted = true
        }

        ColumnLayout {
            anchors {
                fill: parent
                margins: 12
            }
            spacing: 8

            // Cabecera
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Image {
                    width: 14; height: 14
                    source: Theme.iconsPath + "apps.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: root.visible && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }

                Text {
                    text: I18n.t("lockscreen.editor.add_widget_title", "Añadir Widget")
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                    Layout.fillWidth: true
                }

                Rectangle {
                    width: 22; height: 22; radius: 6
                    color: closeHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14) : "transparent"
                    HoverHandler { id: closeHov }
                    Image {
                        anchors.centerIn: parent
                        width: 11; height: 11
                        source: Theme.iconsPath + "close.svg"
                        sourceSize: Qt.size(11, 11)
                        layer.enabled: root.visible && !GamemodeService.gamemodeActive
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.addWidgetPopoverOpen = false
                    }
                }
            }

            // Buscador
            Rule9TextInput {
                id: widgetSearchInput
                text: root.searchQuery
                placeholder: I18n.t("lockscreen.editor.search_widgets", "Buscar reloj, texto, forma, audio…")
                showClearBtn: true
                onTextModified: txt => root.searchQuery = txt
            }

            // Categorías
            Flow {
                Layout.fillWidth: true
                spacing: 5

                Repeater {
                    model: root.categories
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isCur: root.selectedCategory === modelData.id
                        height: 22
                        implicitWidth: catTxt.implicitWidth + 14
                        radius: 6
                        color: isCur
                            ? Theme.accent
                            : (catHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                        border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                        border.width: 1
                        HoverHandler { id: catHov }

                        Text {
                            id: catTxt
                            anchors.centerIn: parent
                            text: modelData.label
                            color: isCur ? Theme.surface : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: isCur }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectedCategory = modelData.id
                        }
                    }
                }
            }

            // Grid de Widgets
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Flickable {
                    id: widgetsFlick
                    anchors.fill: parent
                    contentWidth: width - widgetsVbar.reservedSpace
                    contentHeight: widgetsGrid.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    CustomScrollBar {
                        id: widgetsVbar
                        flickable: widgetsFlick
                    }

                    GridLayout {
                        id: widgetsGrid
                        width: widgetsFlick.contentWidth
                        columns: 2
                        columnSpacing: 6
                        rowSpacing: 6

                        Repeater {
                            model: root.filteredTemplates
                            delegate: Rectangle {
                                id: tplCard
                                required property var modelData
                                readonly property bool canAdd: root.stateRef ? root.stateRef.canAddObjectType(modelData.type) : true

                                Layout.fillWidth: true
                                Layout.preferredWidth: 0
                                height: 68
                                radius: 9
                                opacity: canAdd ? 1.0 : 0.35
                                enabled: canAdd
                                color: (canAdd && wCardHov.hovered)
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
                                    : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.03, 0.55)
                                border.color: (canAdd && wCardHov.hovered)
                                    ? Theme.accent
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                border.width: (canAdd && wCardHov.hovered) ? 1.5 : 1

                                HoverHandler { id: wCardHov; enabled: canAdd }

                                ColumnLayout {
                                    anchors { fill: parent; margins: 6 }
                                    spacing: 3

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 6
                                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.07, 0.78)
                                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                        border.width: 1

                                        // Preview SVG
                                        Image {
                                            anchors.centerIn: parent
                                            width: 16; height: 16
                                            visible: !!modelData.previewIcon
                                            source: modelData.previewIcon ? (Theme.iconsPath + modelData.previewIcon) : ""
                                            sourceSize: Qt.size(16, 16)
                                            layer.enabled: root.visible && !!modelData.previewIcon && !GamemodeService.gamemodeActive
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: (canAdd && wCardHov.hovered) ? Theme.accent : Theme.text
                                            }
                                        }

                                        // Preview Vector Forma 2D (cero emojis)
                                        Item {
                                            anchors.centerIn: parent
                                            width: 24; height: 16
                                            visible: !modelData.previewIcon && !!modelData.vectorShapeKind

                                            Rectangle {
                                                anchors.centerIn: parent
                                                visible: modelData.vectorShapeKind === "rect" || modelData.vectorShapeKind === "circle"
                                                width: modelData.vectorShapeKind === "circle" ? 14 : 22
                                                height: 14
                                                radius: modelData.vectorShapeKind === "circle" ? 7 : 4
                                                color: (canAdd && wCardHov.hovered) ? Theme.accent : Theme.text
                                            }

                                            Shape {
                                                anchors.centerIn: parent
                                                width: 16; height: 16
                                                visible: modelData.vectorShapeKind === "triangle" || modelData.vectorShapeKind === "star"
                                                ShapePath {
                                                    strokeWidth: 0
                                                    fillColor: (canAdd && wCardHov.hovered) ? Theme.accent : Theme.text
                                                    startX: 8; startY: 1
                                                    PathLine { x: modelData.vectorShapeKind === "triangle" ? 15 : 10; y: modelData.vectorShapeKind === "triangle" ? 14 : 6 }
                                                    PathLine { x: modelData.vectorShapeKind === "triangle" ? 1 : 15; y: modelData.vectorShapeKind === "triangle" ? 14 : 6 }
                                                    PathLine { x: modelData.vectorShapeKind === "triangle" ? 8 : 11; y: modelData.vectorShapeKind === "triangle" ? 1 : 9.5 }
                                                    PathLine { x: modelData.vectorShapeKind === "triangle" ? 8 : 13; y: modelData.vectorShapeKind === "triangle" ? 1 : 15 }
                                                    PathLine { x: 8; y: modelData.vectorShapeKind === "triangle" ? 1 : 11.5 }
                                                    PathLine { x: modelData.vectorShapeKind === "triangle" ? 8 : 3; y: modelData.vectorShapeKind === "triangle" ? 1 : 15 }
                                                    PathLine { x: modelData.vectorShapeKind === "triangle" ? 8 : 5; y: modelData.vectorShapeKind === "triangle" ? 1 : 9.5 }
                                                    PathLine { x: modelData.vectorShapeKind === "triangle" ? 8 : 1; y: modelData.vectorShapeKind === "triangle" ? 1 : 6 }
                                                    PathLine { x: modelData.vectorShapeKind === "triangle" ? 8 : 6; y: modelData.vectorShapeKind === "triangle" ? 1 : 6 }
                                                    PathLine { x: 8; y: 1 }
                                                }
                                            }
                                        }

                                        // Preview Texto
                                        Text {
                                            anchors.centerIn: parent
                                            visible: !modelData.previewIcon && !modelData.vectorShapeKind
                                            text: modelData.previewText ?? ""
                                            color: (canAdd && wCardHov.hovered) ? Theme.accent : Theme.text
                                            font {
                                                family: Theme.fontFamily
                                                pixelSize: modelData.type === "clock" ? 11 : 10
                                                bold: !!modelData.previewFontBold
                                                italic: modelData.fontItalic ?? false
                                            }
                                        }
                                    }

                                    Text {
                                        text: modelData.name
                                        color: (canAdd && wCardHov.hovered) ? Theme.accent : Theme.muted
                                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignHCenter
                                        Layout.fillWidth: true
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: canAdd
                                    cursorShape: canAdd ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: {
                                        if (!root.stateRef) return
                                        root.stateRef.addNewObjectFromTemplate(modelData)
                                        root.stateRef.addWidgetPopoverOpen = false
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
