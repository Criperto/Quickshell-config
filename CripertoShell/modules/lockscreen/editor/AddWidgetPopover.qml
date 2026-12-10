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
        { category: "clock", name: I18n.t("lockscreen.editor.wpop.clock_24_n", "24h Clock"), type: "clock", timeFormat: 0, previewText: Qt.formatDateTime(new Date(), "hh:mm"), previewSub: I18n.t("lockscreen.editor.wpop.clock_24_s", "24h Standard"), previewFontBold: true },
        { category: "clock", name: I18n.t("lockscreen.editor.wpop.clock_sec_n", "Seconds Clock"), type: "clock", timeFormat: 1, previewText: Qt.formatDateTime(new Date(), "hh:mm:ss"), previewSub: I18n.t("lockscreen.editor.wpop.clock_sec_s", "Seconds"), previewFontBold: true },
        { category: "clock", name: I18n.t("lockscreen.editor.wpop.clock_12_n", "12h Clock"), type: "clock", timeFormat: 2, previewText: Qt.formatDateTime(new Date(), "hh:mm AP"), previewSub: I18n.t("lockscreen.editor.wpop.clock_12_s", "AM/PM Format"), previewFontBold: true },
        { category: "clock", name: I18n.t("lockscreen.editor.wpop.clock_h_n", "Hours Only"), type: "clock", timeFormat: 3, previewText: Qt.formatDateTime(new Date(), "hh"), previewSub: I18n.t("lockscreen.editor.wpop.clock_h_s", "Hours"), previewFontBold: true },
        { category: "clock", name: I18n.t("lockscreen.editor.wpop.clock_m_n", "Minutes Only"), type: "clock", timeFormat: 4, previewText: Qt.formatDateTime(new Date(), "mm"), previewSub: I18n.t("lockscreen.editor.wpop.clock_m_s", "Minutes"), previewFontBold: true },
        { category: "clock", name: I18n.t("lockscreen.editor.wpop.clock_s_n", "Seconds Only"), type: "clock", timeFormat: 5, previewText: Qt.formatDateTime(new Date(), "ss"), previewSub: I18n.t("lockscreen.editor.wpop.clock_s_s", "Seconds"), previewFontBold: true },
        { category: "clock", name: I18n.t("lockscreen.editor.wpop.clock_v_n", "Vertical Clock"), type: "clock", timeFormat: 6, previewText: Qt.formatDateTime(new Date(), "hh") + "\n" + Qt.formatDateTime(new Date(), "mm"), previewSub: I18n.t("lockscreen.editor.wpop.clock_v_s", "Stacked"), previewFontBold: true },
        { category: "clock", name: I18n.t("lockscreen.editor.wpop.clock_h1_n", "Hour (1st Dig.)"), type: "clock", timeFormat: 7, previewText: Qt.formatDateTime(new Date(), "hh").padStart(2, "0").charAt(0), previewSub: I18n.t("lockscreen.editor.wpop.clock_h1_s", "Hour Tens"), previewFontBold: true },
        { category: "clock", name: I18n.t("lockscreen.editor.wpop.clock_h2_n", "Hour (2nd Dig.)"), type: "clock", timeFormat: 8, previewText: Qt.formatDateTime(new Date(), "hh").padStart(2, "0").charAt(1), previewSub: I18n.t("lockscreen.editor.wpop.clock_h2_s", "Hour Units"), previewFontBold: true },
        { category: "clock", name: I18n.t("lockscreen.editor.wpop.clock_m1_n", "Minute (1st Dig.)"), type: "clock", timeFormat: 9, previewText: Qt.formatDateTime(new Date(), "mm").padStart(2, "0").charAt(0), previewSub: I18n.t("lockscreen.editor.wpop.clock_m1_s", "Minute Tens"), previewFontBold: true },
        { category: "clock", name: I18n.t("lockscreen.editor.wpop.clock_m2_n", "Minute (2nd Dig.)"), type: "clock", timeFormat: 10, previewText: Qt.formatDateTime(new Date(), "mm").padStart(2, "0").charAt(1), previewSub: I18n.t("lockscreen.editor.wpop.clock_m2_s", "Minute Units"), previewFontBold: true },
        { category: "clock", name: I18n.t("lockscreen.editor.wpop.clock_2x2_n", "2×2 Clock"), type: "clock", isCompositeClock2x2: true, previewText: Qt.formatDateTime(new Date(), "hh").padStart(2, "0").split("").join(" ") + "\n" + Qt.formatDateTime(new Date(), "mm").padStart(2, "0").split("").join(" "), previewSub: I18n.t("lockscreen.editor.wpop.clock_2x2_s", "4-Digit Group"), previewFontBold: true },
        { category: "clock", name: I18n.t("lockscreen.editor.wpop.analog_clock_n", "Analog Clock"), type: "clock", isAnalogClockGroup: true, previewIcon: "watch.svg", previewSub: I18n.t("lockscreen.editor.wpop.analog_clock_s", "Editable Shapes Group"), previewFontBold: true },

        // Texto y clima
        { category: "info", name: I18n.t("lockscreen.editor.wpop.date_full_n", "Full Date"), type: "date", dateFormat: 0, previewText: (I18n.tArr("common.calendar.days_long") && I18n.tArr("common.calendar.days_long")[new Date().getDay()] ? I18n.tArr("common.calendar.days_long")[new Date().getDay()] : "Monday") + ", " + new Date().getDate(), previewSub: I18n.t("lockscreen.editor.wpop.date_full_s", "Day & Number"), previewFontBold: false },
        { category: "info", name: I18n.t("lockscreen.editor.wpop.date_num_n", "Numeric Date"), type: "date", dateFormat: 1, previewText: Qt.formatDateTime(new Date(), "dd/MM/yyyy"), previewSub: I18n.t("lockscreen.editor.wpop.date_num_s", "D/M/Y"), previewFontBold: false },
        { category: "info", name: I18n.t("lockscreen.editor.wpop.text_n", "Text / Quote"), type: "custom_text", customContent: "Quickshell Lockscreen", fontItalic: true, previewText: "Aa", previewSub: I18n.t("lockscreen.editor.wpop.text_s", "Custom Text"), previewFontBold: false },
        { category: "info", name: I18n.t("lockscreen.editor.wpop.temp_n", "Temperature"), type: "weather_temp", baseWidth: 80, baseHeight: 40, baseFontSize: 32, previewText: (typeof WeatherService !== "undefined" && WeatherService.currentTemp !== undefined && !isNaN(WeatherService.currentTemp)) ? Math.round(WeatherService.currentTemp) + "°" : "20°", previewSub: I18n.t("lockscreen.editor.wpop.temp_s", "Current Weather"), previewFontBold: true },
        { category: "info", name: I18n.t("lockscreen.editor.wpop.wicon_n", "Weather Icon"), type: "weather_icon", baseWidth: 36, baseHeight: 36, previewIcon: "weather/sunny.svg", previewSub: I18n.t("lockscreen.editor.wpop.wicon_s", "Condition"), previewFontBold: true },
        { category: "info", name: I18n.t("lockscreen.editor.wpop.progress_n", "Meter / Progress"), type: "progress_widget", baseWidth: 220, baseHeight: 22, previewIcon: "chart-line.svg", previewSub: I18n.t("lockscreen.editor.wpop.progress_s", "Bar or Ring"), previewFontBold: true },
        { category: "info", name: I18n.t("lockscreen.editor.wpop.pill_n", "Status Pill"), type: "status_pill", baseWidth: 136, baseHeight: 32, previewIcon: "activity.svg", previewSub: I18n.t("lockscreen.editor.wpop.pill_s", "Net / BT / Mic"), previewFontBold: true },
        { category: "info", name: I18n.t("lockscreen.editor.wpop.avatar_n", "User Avatar"), type: "user_avatar", baseWidth: 88, baseHeight: 88, previewIcon: "smile.svg", previewSub: I18n.t("lockscreen.editor.wpop.avatar_s", "Circular Photo"), previewFontBold: true },
        { category: "info", name: I18n.t("lockscreen.editor.wpop.notif_n", "Notifications"), type: "notif_badge", baseWidth: 72, baseHeight: 34, previewIcon: "notifications.svg", previewSub: I18n.t("lockscreen.editor.wpop.notif_s", "Counter Badge"), previewFontBold: true },
        { category: "info", name: I18n.t("lockscreen.editor.wpop.nlist_n", "Notification List"), type: "notif_list", baseWidth: 360, baseHeight: 340, previewIcon: "notifications.svg", previewSub: I18n.t("lockscreen.editor.wpop.nlist_s", "Dynamic Cards"), previewFontBold: true },
        { category: "info", name: I18n.t("lockscreen.editor.wpop.nicon_n", "Notification Icon"), type: "notif_icon", baseWidth: 42, baseHeight: 42, previewIcon: "image.svg", previewSub: I18n.t("lockscreen.editor.wpop.nicon_s", "App / Attachment"), previewFontBold: true },

        // Formas y recorte
        { category: "shapes", name: I18n.t("lockscreen.editor.wpop.rect_n", "Rectangle / Card"), type: "shape", shapeType: "rectangle", baseWidth: 260, baseHeight: 140, radiusUniform: 16, vectorShapeKind: "rect", previewSub: I18n.t("lockscreen.editor.wpop.rect_s", "2D Shape"), previewFontBold: true },
        { category: "shapes", name: I18n.t("lockscreen.editor.wpop.circle_n", "Circle / Badge"), type: "shape", shapeType: "circle", baseWidth: 160, baseHeight: 160, vectorShapeKind: "circle", previewSub: I18n.t("lockscreen.editor.wpop.circle_s", "2D Shape"), previewFontBold: true },
        { category: "shapes", name: I18n.t("lockscreen.editor.wpop.tri_n", "Triangle"), type: "shape", shapeType: "triangle", baseWidth: 180, baseHeight: 160, polygonSides: 3, polygonRadius: 0.0, vectorShapeKind: "triangle", previewSub: I18n.t("lockscreen.editor.wpop.tri_s", "Vector"), previewFontBold: true },
        { category: "shapes", name: I18n.t("lockscreen.editor.wpop.star_n", "Star"), type: "shape", shapeType: "star", baseWidth: 160, baseHeight: 160, starPoints: 5, starRatio: 0.382, starRadius: 0.0, vectorShapeKind: "star", previewSub: I18n.t("lockscreen.editor.wpop.star_s", "Vector"), previewFontBold: true },
        { category: "shapes", name: I18n.t("lockscreen.editor.wpop.wmask_n", "Background Cutout"), type: "wallpaper_mask", isMask: true, maskModelName: "birefnet-general", maskChoke: 1.5, invertMask: false, previewIcon: "wallpaper.svg", previewSub: I18n.t("lockscreen.editor.wpop.wmask_s", "AI Depth"), previewFontBold: true },

        // Seguridad y energía
        { category: "security", name: I18n.t("lockscreen.editor.wpop.pwd_in_n", "Password Field"), type: "password_input", previewIcon: "lock.svg", previewSub: I18n.t("lockscreen.editor.wpop.pwd_in_s", "Password"), previewFontBold: true },
        { category: "security", name: I18n.t("lockscreen.editor.wpop.pwd_sub_n", "Submit Button"), type: "password_submit", iconName: "send.svg", previewIcon: "send.svg", previewSub: I18n.t("lockscreen.editor.wpop.pwd_sub_s", "Confirm"), previewFontBold: true },
        { category: "security", name: I18n.t("lockscreen.editor.wpop.auth_fb_n", "Status Message"), type: "auth_feedback", iconName: "alert.svg", previewIcon: "alert.svg", previewSub: I18n.t("lockscreen.editor.wpop.auth_fb_s", "Auth Notices"), previewFontBold: true },
        { category: "security", name: I18n.t("lockscreen.editor.wpop.pwr_shut_n", "Shut Down"), type: "power_shutdown", powerAction: "shutdown", iconName: "shutdown.svg", previewIcon: "shutdown.svg", previewSub: I18n.t("lockscreen.editor.wpop.pwr_s", "Power"), previewFontBold: true },
        { category: "security", name: I18n.t("lockscreen.editor.wpop.pwr_reboot_n", "Reboot"), type: "power_reboot", powerAction: "reboot", iconName: "reboot.svg", previewIcon: "reboot.svg", previewSub: I18n.t("lockscreen.editor.wpop.pwr_s", "Power"), previewFontBold: true },
        { category: "security", name: I18n.t("lockscreen.editor.wpop.pwr_susp_n", "Suspend"), type: "power_suspend", powerAction: "suspend", iconName: "suspend.svg", previewIcon: "suspend.svg", previewSub: I18n.t("lockscreen.editor.wpop.pwr_s", "Power"), previewFontBold: true },
        { category: "security", name: I18n.t("lockscreen.editor.wpop.pwr_log_n", "Log Out"), type: "power_logout", powerAction: "logout", iconName: "logout.svg", previewIcon: "logout.svg", previewSub: I18n.t("lockscreen.editor.wpop.pwr_s", "Power"), previewFontBold: true },

        // Multimedia
        { category: "media", name: I18n.t("lockscreen.editor.wpop.mart_n", "Music Cover"), type: "media_art", iconName: "music-note.svg", previewIcon: "music-note.svg", previewSub: I18n.t("lockscreen.editor.wpop.mart_s", "Album Art"), previewFontBold: true },
        { category: "media", name: I18n.t("lockscreen.editor.wpop.mtitle_n", "Song Title"), type: "media_title", baseFontSize: 20, previewText: I18n.t("lockscreen.editor.wpop.mtitle_s", "Title"), previewSub: "MPRIS", previewFontBold: true },
        { category: "media", name: I18n.t("lockscreen.editor.wpop.martist_n", "Song Artist"), type: "media_artist", baseFontSize: 16, previewText: I18n.t("lockscreen.editor.wpop.martist_s", "Artist"), previewSub: "MPRIS", previewFontBold: false },
        { category: "media", name: I18n.t("lockscreen.editor.wpop.mpos_n", "Audio Position"), type: "media_position", baseFontSize: 16, previewText: "01:15", previewSub: I18n.t("lockscreen.editor.wpop.mpos_s", "Progress"), previewFontBold: false },
        { category: "media", name: I18n.t("lockscreen.editor.wpop.mdur_n", "Audio Duration"), type: "media_duration", baseFontSize: 16, previewText: "03:32", previewSub: I18n.t("lockscreen.editor.wpop.mdur_s", "Total"), previewFontBold: false },
        { category: "media", name: I18n.t("lockscreen.editor.wpop.mlyrics_n", "Song Lyrics"), type: "media_lyrics", baseWidth: 320, baseHeight: 42, baseFontSize: 16, previewIcon: "library-music.svg", previewSub: I18n.t("lockscreen.editor.wpop.mlyrics_s", "Live Lyrics"), previewFontBold: false },
        { category: "media", name: I18n.t("lockscreen.editor.wpop.mplay_n", "Play / Pause"), type: "media_play_pause", mediaAction: "play_pause", iconName: "play.svg", previewIcon: "play.svg", previewSub: I18n.t("lockscreen.editor.wpop.mctrl_s", "Audio Control"), previewFontBold: true },
        { category: "media", name: I18n.t("lockscreen.editor.wpop.mprev_n", "Previous"), type: "media_prev", mediaAction: "prev", iconName: "skip-back.svg", previewIcon: "skip-back.svg", previewSub: I18n.t("lockscreen.editor.wpop.mctrl_s", "Audio Control"), previewFontBold: true },
        { category: "media", name: I18n.t("lockscreen.editor.wpop.mnext_n", "Next"), type: "media_next", mediaAction: "next", iconName: "skip-forward.svg", previewIcon: "skip-forward.svg", previewSub: I18n.t("lockscreen.editor.wpop.mctrl_s", "Audio Control"), previewFontBold: true },
        { category: "media", name: I18n.t("lockscreen.editor.wpop.mshuf_n", "Shuffle"), type: "media_shuffle", mediaAction: "shuffle", iconName: "shuffle.svg", previewIcon: "shuffle.svg", previewSub: I18n.t("lockscreen.editor.wpop.mctrl_s", "Audio Control"), previewFontBold: true },
        { category: "media", name: I18n.t("lockscreen.editor.wpop.mrep_n", "Repeat"), type: "media_loop", mediaAction: "loop", iconName: "repeat.svg", previewIcon: "repeat.svg", previewSub: I18n.t("lockscreen.editor.wpop.mctrl_s", "Audio Control"), previewFontBold: true }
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
            shadowEnabled: !GamemodeService.gamemodeActive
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
                    layer.enabled: root.visible
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }

                Text {
                    text: I18n.t("lockscreen.editor.add_widget_title", "Add Widget")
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
                        layer.enabled: root.visible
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
                                            layer.enabled: root.visible && !!modelData.previewIcon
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
