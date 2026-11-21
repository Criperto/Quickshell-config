// ─────────────────────────────────────────────────────────────────────────────
// NotificationOsd.qml  —  OSD transitorio de notificaciones D-Bus (máx 5 pills)
//
// Requiere en hyprland.conf:
//   layerrule = blur,       notif_osd
//   layerrule = ignorezero, notif_osd
//
// Ciclo de vida de una notif en el OSD (post-migración):
//   1. D-Bus recibe notif  → NotificationStore._processNotif() → addToStore() + addToOsd()
//   2. Timer expira        → NotificationStore.removeFromOsd()   [solo OSD; D-Bus vivo en store]
//   3. Botón X del OSD     → NotificationStore.removeFromOsd()   [ídem]
//   4. Botón de acción     → NotificationStore.invokeAction() [dismissea D-Bus + quita OSD]
//   5. D-Bus cierra notif  → NotificationStore._removeInternal() → removeFromOsd() → osdItemRemoved
//
// La diferencia clave: removeFromOsd() NUNCA llama notif.dismiss(). El dismiss
// solo ocurre desde NotificationStore, lo que permite invocar acciones desde el
// popup aunque el OSD ya expiró.
//
// Freeze (expandido):
//   Al expandir   → NotificationStore.freezeOsdTimer(curr)         — pausa el countdown
//   Al colapsar   → NotificationStore.unfreezeOsdTimer(prev, 3000) — reanuda con 3 s extra
//   Notifs con acciones nunca tienen timer
// ─────────────────────────────────────────────────────────────────────────────
import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: root

    // ── Soporte Multi-Monitor Dinámico ────────────────────────────────────────
    function resolveFocusedScreen(): ShellScreen {
        var scrs = Quickshell.screens;
        if (!scrs || scrs.length === 0) return null;
        if (scrs.length === 1) return scrs[0];
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) {
            var found = scrs.find(s => s.name === Hyprland.focusedMonitor.name);
            if (found) return found;
        }
        return scrs[0];
    }

    readonly property ShellScreen currentFocusedScreen: resolveFocusedScreen()

    // ── Estado del OSD ────────────────────────────────────────────────────────
    property int expandedId:  -1    // ID de la notif expandida, -1 si ninguna
    property int _prevExp:    -1    // ID previo, para el freeze/unfreeze

    property int draggingNid: -1
    property real draggingOffset: 0
    property int draggingListIndex: {
        if (draggingNid === -1) return -1
        var c = NotificationStore.osdModel.count
        for (var i = 0; i < c; i++) {
            if (NotificationStore.osdModel.get(i).notifId === draggingNid) return i
        }
        return -1
    }

    // ── Freeze/unfreeze timer al expandir/colapsar ────────────────────────────
    onExpandedIdChanged: {
        var prev = _prevExp
        var curr = expandedId

        // Al colapsar o cambiar de notif: reanudar timer de la anterior
        if (prev !== -1 && prev !== curr) {
            var hasActions = false
            var urgency    = 1
            for (var i = 0; i < NotificationStore.osdModel.count; i++) {
                var item = NotificationStore.osdModel.get(i)
                if (item.notifId === prev) {
                    var btns   = (function() { try { return JSON.parse(item.actionButtons || "[]") } catch(e) { return [] } })()
                    var defId  = item.defaultIdentifier || ""
                    hasActions = (btns.length > 0) || (defId !== "")
                    urgency    = item.urgency
                    break
                }
            }
            if (!hasActions && urgency !== 2)
                NotificationStore.unfreezeOsdTimer(prev, 3000)
        }

        // Al expandir: pausar el timer
        if (curr !== -1) NotificationStore.freezeOsdTimer(curr)

        _prevExp = curr
    }

    // ── Sincronizar estado visual con el Store ────────────────────────────────
    // Cuando el Store quita una pill (timer, dismiss externo, invokeAction),
    // el OSD limpia su propio estado visual.
    Connections {
        target: NotificationStore
        function onOsdItemRemoved(nid) {
            if (draggingNid === nid) {
                draggingNid    = -1
                draggingOffset = 0
            }
            if (expandedId === nid) expandedId = -1
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // INSTANCIAS POR PANTALLA (Multi-Monitor)
    // ─────────────────────────────────────────────────────────────────────────
    Variants {
        model: Quickshell.screens

        Scope {
            id: screenScope
            required property ShellScreen modelData

            readonly property bool isTargetScreen: {
                if (!screenScope.modelData) return false;
                var mode = NotifOsdConfig.monitorMode;
                if (mode === "all") return true;
                if (mode === "primary") {
                    var scrs = Quickshell.screens;
                    return (scrs && scrs.length > 0 && scrs[0].name === screenScope.modelData.name);
                }
                // mode === "focused"
                var foc = root.currentFocusedScreen;
                return foc ? (foc.name === screenScope.modelData.name) : true;
            }

            // ─────────────────────────────────────────────────────────────────
            // VENTANA 1 — Backdrop de dismiss
            // Clic fuera de la pill expandida la colapsa
            // ─────────────────────────────────────────────────────────────────
            LazyLoader {
                active: root.expandedId !== -1 && screenScope.isTargetScreen

                PanelWindow {
                    screen:                      screenScope.modelData
                    WlrLayershell.namespace:     "notif_backdrop"
                    WlrLayershell.layer:         WlrLayer.Top
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                    anchors.top: true; anchors.left: true; anchors.right: true; anchors.bottom: true
                    exclusiveZone: 0
                    exclusionMode: ExclusionMode.Ignore
                    color: "transparent"

                    MouseArea {
                        anchors.fill: parent
                        cursorShape:  Qt.ArrowCursor
                        onClicked:    root.expandedId = -1
                    }
                }
            }

            // ─────────────────────────────────────────────────────────────────
            // VENTANA 2 — Pills (notificaciones visibles en el OSD)
            // ─────────────────────────────────────────────────────────────────
            property bool _osdLinger: false
            Timer {
                id: osdLingerTimer
                interval: 400
                repeat: false
                onTriggered: screenScope._osdLinger = false
            }
            Connections {
                target: NotificationStore.osdModel
                function onCountChanged() {
                    if (NotificationStore.osdModel.count > 0) {
                        osdLingerTimer.stop()
                        screenScope._osdLinger = true
                    } else {
                        osdLingerTimer.restart()
                    }
                }
            }

            LazyLoader {
                active: screenScope.isTargetScreen && (NotificationStore.osdModel.count > 0 || screenScope._osdLinger)

                PanelWindow {
                    screen:                      screenScope.modelData
                    WlrLayershell.namespace:     "notif_osd"
                    WlrLayershell.layer:         WlrLayer.Overlay
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                    anchors.top: true; anchors.left: true; anchors.right: true; anchors.bottom: true
                    exclusiveZone: 0
                    exclusionMode: ExclusionMode.Ignore
                    color: "transparent"

                    ListView {
                        id: pillList
                        width:       Math.min(NotifOsdConfig.listWidth, screenScope.modelData ? (screenScope.modelData.width - 32) : NotifOsdConfig.listWidth)
                        height:      contentHeight
                        clip:        false
                        spacing:     NotifOsdConfig.pillSpacing
                        model:       NotificationStore.osdModel
                anchors.horizontalCenter: parent.horizontalCenter
                y: BarStyleConfig.barAtBottom
                   ? (parent.height - contentHeight - BarStyleConfig.barBottomOffset - 8)
                   : (BarStyleConfig.barTopOffset + 8)
                interactive: false

                // add: Transition removido — ídem que remove, el Transition global
                // del ListView corta animaciones intermedias cuando llegan varias
                // notifs seguidas. Cada delegate maneja su propia entrada.
                // remove: Transition removido — cada delegate maneja su propia
                // animación de salida con ListView.delayRemove + ListView.onRemove,
                // lo que garantiza que TODOS los ítems animen aunque se remuevan
                // varios al mismo tiempo (el Transition del ListView es poco
                // confiable en ese caso y solo ejecuta la última pill).
                addDisplaced:    Transition {
    enabled: Theme.animationsEnabled
     NumberAnimation { property: "y"; duration: 150; easing.type: Easing.OutCubic } }
                removeDisplaced: Transition {
    enabled: Theme.animationsEnabled
     NumberAnimation { property: "y"; duration: 150; easing.type: Easing.OutCubic } }

                // ── Delegate: una píldora por notificación ────────────────────
                delegate: Item {
                    id: del

                    property int    nid:               (model && model.notifId !== undefined) ? model.notifId : -1
                    onNidChanged: {
                        if (typeof pill !== "undefined") {
                            pill.dragX = 0
                        }
                    }
                    property int    listIndex:         index
                    property string appName:           (model && model.appName) || ""
                    property string appIcon:           (model && model.appIcon) || ""
                    property string summary:           (model && model.summary) || ""
                    property string bodyRaw:           (model && model.bodyRaw) || ""
                    property string bodyPlain:         (model && model.bodyPlain) || ""
                    property int    urgency:           (model && model.urgency !== undefined) ? model.urgency : 1
                    property string imgSrc:            (model && model.imgSrc) || ""
                    property int    progressValue:     (model && model.progressValue !== undefined) ? model.progressValue : -1
                    property string defaultIdentifier: (model && model.defaultIdentifier) || ""
                    property var    actionButtons:     {
                        if (!model) return [];
                        try { return JSON.parse(model.actionButtons || "[]") } catch(e) { return [] }
                    }
                    property bool   userCollapsed:     false
                    property bool   expanded:          !userCollapsed && (root.expandedId === nid || (del.progressValue >= 0 && root.expandedId === -1))
                    property real   collapseFactor:    1.0   // 1=normal, 0=colapsado (al remover)
                    // Offset Y de entrada: sale detrás del panel (arriba o abajo según config).
                    // barAtBottom=false → las pills crecen hacia abajo, el panel está arriba → entran desde arriba (-40)
                    // barAtBottom=true  → las pills crecen hacia arriba, el panel está abajo → entran desde abajo (+40)
                    property real   entryOffsetY:      BarStyleConfig.barAtBottom ? 40 : -40
                    // Offset Y de salida: la pill se desliza hacia el panel al desaparecer.
                    property real   exitOffsetY:       0

                    opacity: 0                              // arranca oculto; addAnim lleva a 1
                    width:   pillList.width
                    height:  pill.height * collapseFactor

                    // ── Animación de entrada por delegate ─────────────────────
                    // Slide vertical desde el panel hacia afuera + fade-in.
                    // La dirección del slide se invierte según barAtBottom.
                    Component.onCompleted: addAnim.start()
                    ListView.onAdd: if (!addAnim.running && opacity < 1) addAnim.start()

                    SequentialAnimation {
                        id: addAnim
                        ParallelAnimation {
                            NumberAnimation { target: del; property: "opacity";      from: 0;   to: 1; duration: Theme.animationsEnabled ? 280 : 0; easing.type: Easing.OutCubic }
                            NumberAnimation { target: del; property: "entryOffsetY"; from: BarStyleConfig.barAtBottom ? 40 : -40; to: 0; duration: Theme.animationsEnabled ? 380 : 0; easing.type: Easing.OutCubic }
                        }
                    }

                    // ── Animación de salida por delegate ─────────────────────
                    // Fade + colapso de altura + slide hacia el panel (dirección invertida si barAtBottom).
                    ListView.delayRemove: removeAnim.running
                    ListView.onRemove: removeAnim.start()

                    SequentialAnimation {
                        id: removeAnim
                        ParallelAnimation {
                            NumberAnimation { target: del; property: "opacity";        from: 1; to: 0; duration: Theme.animationsEnabled ? 320 : 0; easing.type: Easing.InCubic }
                            NumberAnimation { target: del; property: "collapseFactor"; from: 1; to: 0; duration: Theme.animationsEnabled ? 320 : 0; easing.type: Easing.InCubic }
                            // Deslizar hacia el panel: positivo (abajo) si barAtBottom, negativo (arriba) si barAtTop
                            NumberAnimation { target: del; property: "exitOffsetY"; from: 0; to: BarStyleConfig.barAtBottom ? 24 : -24; duration: Theme.animationsEnabled ? 300 : 0; easing.type: Easing.InCubic }
                        }
                    }

                    // Medidor invisible para el ancho dinámico colapsado
                    Text {
                        id: pillWidthMeasure
                        visible: false
                        text: del.summary.trim() + (del.bodyPlain.trim() !== "" ? ":  " + del.bodyPlain.trim() : "")
                        font: Qt.font({ "pixelSize": 13 })
                    }

                    // ── Píldora (contenedor principal) ────────────────────────
                    Rectangle {
                        id: pill

                        // baseWidth = ancho "natural" sin tomar en cuenta el drag.
                        // El width real se reduce con dragX para que al deslizar
                        // se achique manteniendo el radius correcto (en lugar de
                        // usar transform.scale que distorsiona el border-radius).
                        property real baseWidth: del.expanded
                            ? parent.width
                            : Math.max(NotifOsdConfig.minPillWidth, Math.min(
                                pillWidthMeasure.implicitWidth + (del.appIcon !== "" ? 23 : 0) + NotifOsdConfig.pillPadding,
                                parent.width))

                        property real baseCenter: (del.width - baseWidth) / 2
                        property real dragX: 0
                        property real adjX: {
                            if (root.draggingListIndex === -1) return 0
                            if (root.draggingNid === del.nid) return 0
                            var dist = Math.abs(del.listIndex - root.draggingListIndex)
                            var factor = dist === 1 ? 0.35 : (dist === 2 ? 0.15 : 0.0)

                            var offset = root.draggingOffset * factor
                            var limit = baseWidth / 8
                            if (offset > limit) offset = limit
                            if (offset < -limit) offset = -limit
                            return offset
                        }

                        // Compensa el achique para que la pill quede centrada en
                        // el mismo punto que cuando width === baseWidth.
                        x: baseCenter + (baseWidth - width) / 2 + dragX + adjX

                        Behavior on adjX {
                            enabled: Theme.animationsEnabled
                            SpringAnimation { spring: 4.5; damping: 0.40; epsilon: 0.25 }
                        }
                        Behavior on dragX {
                            enabled: Theme.animationsEnabled && (typeof dragHandler !== "undefined" && !dragHandler.active)
                            SpringAnimation { spring: 5.0; damping: 0.42; epsilon: 0.25 }
                        }

                        width:  Math.max(0, baseWidth - Math.abs(dragX))
                        height: del.expanded ? (expandedContent.implicitHeight + 24) : NotifOsdConfig.pillHeight
                        radius: del.expanded ? 14 : height / 2
                        clip:   true

                        transform: Translate {
                            // Combinar offset de entrada y de salida en un solo Translate
                            y: del.entryOffsetY + del.exitOffsetY
                        }

                        color: BarStyleConfig.appletBgColor

                        DragHandler {
                            id: dragHandler
                            target: null
                            xAxis.enabled: true
                            yAxis.enabled: false

                            onTranslationChanged: {
                                var tx = translation.x
                                var maxDrag = pill.baseWidth
                                if (tx > maxDrag) tx = maxDrag
                                if (tx < -maxDrag) tx = -maxDrag

                                pill.dragX = tx
                                root.draggingOffset = tx
                            }

                            onActiveChanged: {
                                if (active) {
                                    root.draggingNid = del.nid
                                    // Pausar el timer mientras se mantiene presionado
                                    // (para cuando se intenta deslizar pero no se descarta)
                                    if (!del.expanded) NotificationStore.freezeOsdTimer(del.nid)
                                } else {
                                    root.draggingNid = -1
                                    root.draggingOffset = 0

                                    if (Math.abs(pill.dragX) > pill.baseWidth / 8) {
                                        // Pasó el threshold: terminar de deslizar
                                        // hacia el lado y luego remover.
                                        var dir = pill.dragX > 0 ? 1 : -1
                                        dismissSwipeAnim.to = dir * pill.baseWidth
                                        dismissSwipeAnim.restart()
                                    } else {
                                        // No se descartó: reanudar timer con tiempo reducido
                                        // Solo si no está expandida y no es urgencia crítica
                                        if (!del.expanded && del.urgency !== 2) {
                                            var hasActions = del.actionButtons.length > 0 || del.defaultIdentifier !== ""
                                            if (!hasActions) {
                                                var resumeMs
                                                if (NotificationStore.osdTimerUsedDefault(del.nid)) {
                                                    resumeMs = Math.round(NotifOsdConfig.defaultExpireMs / 2)
                                                } else {
                                                    resumeMs = 3000
                                                }
                                                NotificationStore.unfreezeOsdTimer(del.nid, resumeMs)
                                            }
                                        }
                                        pill.dragX = 0
                                    }
                                }
                            }
                        }

                        NumberAnimation {
                            id: dismissSwipeAnim
                            target: pill
                            property: "dragX"
                            duration: 220
                            easing.type: Easing.OutCubic
                            onFinished: NotificationStore.removeFromOsd(del.nid)
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (Math.abs(pill.dragX) > 5) return;

                                if (del.expanded) {
                                    if (del.defaultIdentifier !== "") {
                                        NotificationStore.invokeAction(del.nid, del.defaultIdentifier)
                                    } else {
                                        del.userCollapsed = true
                                        root.expandedId = -1
                                    }
                                } else {
                                    del.userCollapsed = false
                                    root.expandedId = del.nid
                                }
                            }
                        }

                        Item {
                            anchors.fill: parent
                            opacity: Math.max(0, 1 - (Math.abs(pill.dragX) / pill.baseWidth))

                            // ── Vista colapsada ───────────────────────────────────
                            RowLayout {
                                id: collapsedRow
                                height: 32; y: 0; spacing: 7
                                opacity: del.expanded ? 0 : 1
                                anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 14 }

                            Rectangle {
                                Layout.preferredWidth:  16
                                Layout.preferredHeight: 16
                                Layout.alignment: Qt.AlignVCenter
                                visible: del.appIcon !== ""
                                radius: 4;  clip: true;  color: "transparent"
                                Image {
                                    anchors.fill: parent
                                    source: del.appIcon !== "" ? NotificationStore.resolveIconUrl(del.appIcon) : ""
                                    sourceSize: Qt.size(16, 16)
                                    fillMode:   Image.PreserveAspectFit
                                    smooth:     true
                                }
                            }

                            Row {
                                Layout.fillWidth: true;  spacing: 0;  clip: true
                                Text {
                                    text:  del.summary.trim() + (del.bodyPlain.trim() !== "" ? ":  " : "")
                                    color: Theme.text;  elide: Text.ElideRight
                                    maximumLineCount: 1
                                    font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                                }
                                Text {
                                    visible: del.bodyPlain.trim() !== ""
                                    text:    del.bodyPlain.trim()
                                    color:   Theme.text;  elide: Text.ElideRight
                                    maximumLineCount: 1
                                    width:   Math.max(0, parent.width - parent.children[0].implicitWidth)
                                    font { family: Theme.fontFamily; pixelSize: 13 }
                                }
                            }
                            Behavior on opacity {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 80 } }
                            }

                            // Micro-barra de progreso cuando la píldora está colapsada
                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 3
                                radius: 1.5
                                clip: true
                                visible: !del.expanded && del.progressValue >= 0
                                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                                Rectangle {
                                    height: parent.height
                                    radius: parent.radius
                                    width: parent.width * Math.max(0, Math.min(100, del.progressValue)) / 100
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: Theme.accent }
                                        GradientStop { position: 1.0; color: Theme.success }
                                    }
                                    Behavior on width {
                                        enabled: Theme.animationsEnabled
                                        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                                    }
                                }
                            }
                        }

                        // ── Vista expandida ───────────────────────────────────
                        Column {
                            id: expandedContent
                            spacing: 8
                            opacity: del.expanded ? 1 : 0
                            // Width fijo a baseWidth (no al pill.width achicado por
                            // drag) → contenido no reflowa → height del pill estable
                            // mientras se desliza.
                            x: 16
                            width: pill.baseWidth - 32
                            // Cuando barAtBottom la pill crece hacia arriba (anchor bottom),
                            // cuando barAtTop crece hacia abajo (anchor top).
                            anchors {
                                top:          BarStyleConfig.barAtBottom ? undefined : parent.top
                                bottom:       BarStyleConfig.barAtBottom ? parent.bottom : undefined
                                topMargin:    BarStyleConfig.barAtBottom ? 0 : 12
                                bottomMargin: BarStyleConfig.barAtBottom ? 12 : 0
                            }

                            // Cabecera: [ícono] [appName] [badge] [×]
                            RowLayout {
                                width: parent.width;  spacing: 6

                                Item {
                                    readonly property bool bothPresent: del.imgSrc !== "" && del.appIcon !== ""
                                    Layout.preferredWidth:  bothPresent ? 33 : 24
                                    Layout.preferredHeight: bothPresent ? 33 : 24
                                    Layout.alignment: Qt.AlignVCenter
                                    visible: del.imgSrc !== "" || del.appIcon !== ""

                                    // Icono principal (imgSrc si existe, si no appIcon)
                                    // ClippingRectangle → recorta a radius (Rectangle no lo hace)
                                    ClippingRectangle {
                                        width: 24;  height: 24
                                        x: 0;  y: 0
                                        radius: 6;  color: "transparent"
                                        Image {
                                            anchors.fill: parent
                                            source: {
                                                if (del.imgSrc !== "") return del.imgSrc
                                                if (!del.appIcon || del.appIcon === "") return ""
                                                return NotificationStore.resolveIconUrl(del.appIcon)
                                            }
                                        }
                                    }

                                    // Badge appIcon abajo-der (solo si ambos presentes)
                                    Rectangle {
                                        visible: parent.bothPresent
                                        width: 18;  height: 18
                                        anchors.right:  parent.right
                                        anchors.bottom: parent.bottom
                                        radius: 5;  clip: true
                                        color:  Theme.surface
                                        border.color: Qt.rgba(0, 0, 0, 0.35)
                                        border.width: 1
                                        Image {
                                            anchors.fill: parent
                                            anchors.margins: 1
                                            source: (!del.appIcon || del.appIcon === "") ? "" : NotificationStore.resolveIconUrl(del.appIcon)
                                            sourceSize: Qt.size(18, 18)
                                            fillMode:   Image.PreserveAspectFit;  smooth: true
                                        }
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: del.appName;  color: Theme.muted
                                    font.pixelSize: 11;  elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                }
                                Rectangle {
                                    visible: del.urgency === 2 || del.urgency === 0
                                    width:   urgBadge.implicitWidth + 12;  height: 18;  radius: 6
                                    color: del.urgency === 2
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                        : Qt.rgba(Theme.muted.r, Theme.muted.g, Theme.muted.b, 0.15)
                                    Text {
                                        id: urgBadge;  anchors.centerIn: parent
                                        text: del.urgency === 2 ? I18n.t("applets.notifications.urgent") : I18n.t("osd.urgency_low")
                                        color: del.urgency === 2 ? Theme.accent : Theme.muted
                                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                    }
                                }
                                Item {
                                    Layout.preferredWidth: 24;  Layout.preferredHeight: 24
                                    Layout.alignment: Qt.AlignVCenter
                                    Text {
                                        anchors.centerIn: parent;  text: "×"
                                        color: closeHov.containsMouse ? Theme.text : Theme.muted
                                        font.pixelSize: 18
                                        font.family: Theme.fontFamily
                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                             ColorAnimation { duration: 80 } }
                                    }
                                    HoverHandler { id: closeHov }
                                    MouseArea {
                                        anchors.fill: parent;  cursorShape: Qt.PointingHandCursor
                                        // Solo quita la pill; la notif sigue en el popup
                                        onClicked: NotificationStore.removeFromOsd(del.nid)
                                    }
                                }
                            }

                            Rectangle { width: parent.width; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) }

                            Text {
                                width: parent.width;  text: del.summary;  color: Theme.text
                                wrapMode: Text.WordWrap;  visible: del.summary !== ""
                                font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                            }
                            Text {
                                width: parent.width;  text: del.bodyRaw
                                textFormat: Text.StyledText
                                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.82)
                                font.pixelSize: 12;  wrapMode: Text.WordWrap
                                font.family: Theme.fontFamily
                                visible: del.bodyRaw !== "";  lineHeight: 1.35
                                onLinkActivated: Qt.openUrlExternally(link)
                            }

                            // Barra de progreso
                            RowLayout {
                                visible: del.progressValue >= 0
                                width: parent.width;  height: 14;  spacing: 6
                                Item {
                                    Layout.fillWidth: true;  height: 6;  Layout.alignment: Qt.AlignVCenter
                                    Rectangle {
                                        anchors.fill: parent;  radius: 3
                                        color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                                        Rectangle {
                                            width: parent.width * Math.max(0, Math.min(100, del.progressValue)) / 100
                                            height: parent.height;  radius: parent.radius
                                            gradient: Gradient {
                                                orientation: Gradient.Horizontal
                                                GradientStop { position: 0.0; color: Theme.accent }
                                                GradientStop { position: 1.0; color: Theme.success }
                                            }
                                            Behavior on width {
                                                enabled: Theme.animationsEnabled
                                                 NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                }
                                Text { text: del.progressValue + "%"; color: Theme.success; Layout.alignment: Qt.AlignVCenter; font { family: Theme.fontFamily; pixelSize: 9; bold: true } }
                            }

                            // Botones de acción
                            Flow {
                                width: parent.width;  spacing: 6
                                visible: del.actionButtons.length > 0 || del.defaultIdentifier !== ""

                                Rectangle {
                                    visible: del.defaultIdentifier !== ""
                                    height: 28;  width: defaultLabel.implicitWidth + 22;  radius: 8
                                    scale: defaultMa.pressed ? 0.94 : 1.0
                                    Behavior on scale {
                                        enabled: Theme.animationsEnabled
                                         NumberAnimation { duration: 250; easing.type: Easing.OutBack } }
                                    color: defaultMa.pressed
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
                                        : defaultHov.containsMouse
                                          ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                          : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                         ColorAnimation { duration: 100 } }
                                    Rectangle { id: defaultFlash; anchors.fill: parent; radius: 8; color: Theme.accent; opacity: 0 }
                                    SequentialAnimation {
                                        id: defaultFlashAnim
                                        NumberAnimation { target: defaultFlash; property: "opacity"; to: 0.35; duration: 60 }
                                        NumberAnimation { target: defaultFlash; property: "opacity"; to: 0; duration: 200 }
                                    }
                                    Text { id: defaultLabel; anchors.centerIn: parent; text: I18n.t("common.actions.open", "Abrir"); color: Theme.accent; font { family: Theme.fontFamily; pixelSize: 12; bold: true } }
                                    HoverHandler { id: defaultHov }
                                    MouseArea {
                                        id: defaultMa
                                        anchors.fill: parent;  cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            defaultFlashAnim.restart()
                                            NotificationStore.invokeAction(del.nid, del.defaultIdentifier)
                                        }
                                    }
                                }

                                Repeater {
                                    model: del.actionButtons
                                    delegate: Rectangle {
                                        property string label: modelData.text       || ""
                                        property string actId: modelData.identifier || ""
                                        height: 28;  width: actLabel.implicitWidth + 22;  radius: 8
                                        scale: actMa.pressed ? 0.94 : 1.0
                                        Behavior on scale {
                                            enabled: Theme.animationsEnabled
                                             NumberAnimation { duration: 250; easing.type: Easing.OutBack } }
                                        color: actMa.pressed
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
                                            : actHov.containsMouse
                                              ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                              : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                             ColorAnimation { duration: 100 } }
                                        Rectangle { id: actFlashRect; anchors.fill: parent; radius: 8; color: Theme.accent; opacity: 0 }
                                        SequentialAnimation {
                                            id: actFlashAnim
                                            NumberAnimation { target: actFlashRect; property: "opacity"; to: 0.35; duration: 60 }
                                            NumberAnimation { target: actFlashRect; property: "opacity"; to: 0; duration: 200 }
                                        }
                                        Text { id: actLabel; anchors.centerIn: parent; text: label; color: Theme.accent; font { family: Theme.fontFamily; pixelSize: 12; bold: true } }
                                        HoverHandler { id: actHov }
                                        MouseArea {
                                            id: actMa
                                            anchors.fill: parent;  cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                actFlashAnim.restart()
                                                NotificationStore.invokeAction(del.nid, actId)
                                            }
                                        }
                                    }
                                }
                            }

                            Item { implicitHeight: 2 }

                            Behavior on opacity {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 80 } }
                        }

                        Behavior on width {
                            enabled: Theme.animationsEnabled
                            SpringAnimation {
                                spring: 10.00
                                damping: 0.65
                                mass: 1.00
                                epsilon: 0.70
                            }
                        }
                        Behavior on height {
                            enabled: Theme.animationsEnabled
                            SpringAnimation {
                                spring: 10.00
                                damping: 0.65
                                mass: 1.00
                                epsilon: 0.70
                            }
                        }
                        Behavior on radius {
                            enabled: Theme.animationsEnabled
                            SpringAnimation {
                                spring: 10.00
                                damping: 0.65
                                mass: 1.00
                                epsilon: 0.70
                            }
                        }
                    }
                }
            }

            mask: Region { item: pillList }
        }
    }
}
}
}