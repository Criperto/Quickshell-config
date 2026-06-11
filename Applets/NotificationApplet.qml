// ─────────────────────────────────────────────────────────────────────────────
// NotificationPopup.qml  —  Popup histórico de notificaciones
//
// RESPONSABILIDADES:
//   • Mostrar todas las notificaciones guardadas en NotificationStore
//   • Permitir descartar notifs individuales (×) o todas ("Limpiar")
//   • Invocar acciones de botón por D-Bus (incluso si el OSD ya expiró)
//   • Alternar modo Do-Not-Disturb (suprime el OSD; las notifs se siguen guardando)
//
// INTEGRACIÓN CON POPUPMANAGER:
//   Clave: "notifications"
//   El ícono en MainPanel.qml hace toggle("notifications").
//   LazyLoader usa current/previous para sostener el popup durante la animación
//   de cierre sin destruirlo antes de que termine el fade.
//
// ARQUITECTURA DE DATOS:
//   NotificationStore.model (ListModel) → ListView → delegate por notif
//   Cada entrada del modelo tiene:
//     notifId, appName, appIcon, summary, bodyPlain, urgency,
//     imgSrc, progressValue, defaultIdentifier, actionButtons (JSON string), timestamp
//
// FLUJO DE ACCIONES:Icono
//   Botón "Abrir"   → NotificationStore.invokeAction(id, defaultIdentifier)
//   Botones extra   → NotificationStore.invokeAction(id, identifier)
//   Botón ×         → NotificationStore.dismissNotif(id)
//   Botón "Limpiar" → NotificationStore.clearAll()
//   Toggle DND (UI) → NotificationStore.doNotDisturb = !doNotDisturb
//   Toggle DND (ext)→ echo toggle > /tmp/quickshell-dnd   (ver NotificationStore)
// ─────────────────────────────────────────────────────────────────────────────

import ".."
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland

Scope {
    id: root

    property int draggingNid: -1
    property real draggingOffset: 0
    property bool clearingAll: false
    property int draggingListIndex: {
        if (draggingNid === -1) return -1
        var c = NotificationStore.model.count
        for (var i = 0; i < c; i++) {
            if (NotificationStore.model.get(i).notifId === draggingNid) return i
        }
        return -1
    }

    // ─────────────────────────────────────────────────────────────────────────
    // LAZY LOADER
    //
    // active: true cuando el popup está abierto (current) O cerrándose (previous).
    // Mantener active durante el previous evita que el componente se destruya
    // antes de que termine la animación de fade/morph de salida.
    // ─────────────────────────────────────────────────────────────────────────
    LazyLoader {
        active: AppletManager.current === "notifications" || AppletManager.previous === "notifications"

        // ─────────────────────────────────────────────────────────────────────
        // VENTANA FULLSCREEN TRANSPARENTE
        //
        // Cubre toda la pantalla para capturar clics fuera del card y cerrar.
        // WlrLayer.Overlay: encima de ventanas normales, debajo del OSD.
        // WlrKeyboardFocus.None: no roba el foco del teclado.
        // exclusiveZone: 0 → no reserva espacio en el área del panel.
        // ─────────────────────────────────────────────────────────────────────
        PanelWindow {
            id: notifPopupWindow

            screen: AppletManager.anchorScreen ?? Quickshell.screens[0]

            WlrLayershell.namespace:     "notif_applet"
            WlrLayershell.layer:         WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors.top:    true
            anchors.bottom: true
            anchors.left:   true
            anchors.right:  true
            exclusiveZone:  0
            color:          "transparent"

            readonly property real _sideMargin: 8
            function clampX(rawX, w) {
                return Math.max(_sideMargin,
                       Math.min(width - w - _sideMargin, rawX))
            }

            readonly property real effectiveAnchorX:
                AppletManager.current === "notifications"
                    ? AppletManager.anchorX
                    : AppletManager.prevAnchorX

            // ── Safety timer: evita cierre inmediato al abrir ──────────────────────────
            Timer {
                id: _proximityGuard
                interval: 300
                running: false
                repeat: false
            }
            // Reiniciar el guard cada vez que el applet se abre
            Connections {
                target: AppletManager
                function onCurrentChanged() {
                    if (AppletManager.current === "notifications") _proximityGuard.restart()
                }
            }

            // ── Safety timer: evita cierre inmediato tras arrastrar ──────────────────
            Timer {
                id: _postDragGuard
                interval: 700
                running: false
                repeat: false
                onTriggered: {
                    // Al terminar, verificar proximidad con la posición actual del mouse
                    notifProxMouseArea._checkProx(notifProxMouseArea.mouseX, notifProxMouseArea.mouseY)
                }
            }

            // ── Dismiss por proximidad ─────────────────────────────────────────────────
            MouseArea {
                id: notifProxMouseArea
                anchors.fill: parent
                z: 0
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                // Margen = 10% de la dimensión menor de la pantalla, mínimo 80px
                readonly property real _marg: Math.max(80, Math.min(parent.width, parent.height) * 0.10)

                function _checkProx(mx, my) {
                    if (root.draggingNid !== -1) return
                    if (_proximityGuard.running) return
                    if (_postDragGuard.running) return
                    if (morphBg.width <= 0 || morphBg.height <= 0) return

                    var minX = morphBg.x - _marg
                    var maxX = morphBg.x + morphBg.width  + _marg
                    var minY = morphBg.y - _marg
                    var maxY = morphBg.y + morphBg.height + _marg

                    // Corredor seguro hacia el MainPanel (barra superior o inferior)
                    if (AppletManager.barAtBottom) maxY = parent.height
                    else                           minY = 0

                    var inZone = mx >= minX && mx <= maxX && my >= minY && my <= maxY
                    if (!inZone) AppletManager.close()
                }

                Connections {
                    target: root
                    function onDraggingNidChanged() {
                        if (root.draggingNid === -1) {
                            _postDragGuard.restart()
                        }
                    }
                }

                onPositionChanged: (mouse) => _checkProx(mouse.x, mouse.y)
                onClicked: AppletManager.close()
            }

            // Al aparecer el popup marcamos todas las notificaciones como leídas,
            // reseteando el badge del ícono en MainPanel.
            // (MainPanel también llama markAllRead() al hacer toggle, pero este
            // cubre la reapertura sin destrucción del LazyLoader.)
            Component.onCompleted: NotificationStore.markAllRead()

            // ─────────────────────────────────────────────────────────────────
            // FONDO MORFABLE (morphBg)
            //
            // Rectangle separado que anima desde las dimensiones del popup ANTERIOR
            // hasta las del popup ACTUAL, creando el efecto "morph" entre popups
            // (ej: volumen → notificaciones).
            //
            // Patrón de animación:
            //   1. Component.onCompleted: skipAnim=true → snap a prevCardWidth/Height
            //      (dimensiones del popup anterior guardadas en AppletManager).
            //   2. skipAnim=false → bindear a notifCard.width/height.
            //      El Behavior anima desde las dimensiones anteriores a las actuales.
            //   Si no hubo popup anterior (prevCardWidth==0) → snap directo al tamaño final.
            // ─────────────────────────────────────────────────────────────────
            ClippingRectangle {
                id: morphBg

                anchors.top:          AppletManager.barAtBottom ? undefined : parent.top
                anchors.bottom:       AppletManager.barAtBottom ? parent.bottom : undefined
                anchors.topMargin:    AppletManager.barAtBottom ? 0 : (notifPopupWindow.margins.top + AppletManager.barTopOffset + 5)
                anchors.bottomMargin: AppletManager.barAtBottom ? (notifPopupWindow.margins.bottom + AppletManager.barBottomOffset + 5) : 0

                property bool skipAnim: true
                property bool _rebound: false

                readonly property real targetX: {
                    var w = notifCard.width
                    var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                    return AppletManager.calcX(notifPopupWindow.effectiveAnchorX, w, screenW, notifPopupWindow._sideMargin)
                }
                x: targetX
                Behavior on x      { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on width  { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                radius: 16
                color: BarStyleConfig.appletBgColor

                function rebindWhenReady() {
                    if (_rebound || parent.width <= 0) return
                    _rebound = true
                    var hasPrev = AppletManager.prevAnchorX > 0
                                && AppletManager.prevAnchorScreen === AppletManager.anchorScreen
                    if (hasPrev) {
                        skipAnim = false
                        width  = Qt.binding(function() { return notifCard.width  })
                        height = Qt.binding(function() { return notifCard.height })
                        x      = Qt.binding(function() { return morphBg.targetX  })
                    } else {
                        width  = Qt.binding(function() { return notifCard.width  })
                        height = Qt.binding(function() { return notifCard.height })
                        x      = Qt.binding(function() { return morphBg.targetX  })
                        skipAnim = false
                    }
                }

                Component.onCompleted: {
                    // Notif card width=320 ≠ otros applets (280). Si bindeamos width
                    // a prev (280), crece a notifCard.width (320) desde el right edge
                    // mientras x se mueve → asimétrico, "crece a la derecha".
                    // Solución: snap width directo a notifCard.width, solo x anima.
                    width  = notifCard.width
                    height = AppletManager.prevCardHeight > 0 ? AppletManager.prevCardHeight : notifCard.height
                    var sameScreen = AppletManager.prevAnchorScreen === AppletManager.anchorScreen
                    if (AppletManager.prevAnchorX > 0 && sameScreen) {
                        // Warm: x bajo icono prev pero usando width FINAL (notifCard.width)
                        var rawX = AppletManager.prevAnchorX - notifCard.width/2
                        x = parent.width > 0 ? notifPopupWindow.clampX(rawX, notifCard.width) : rawX
                    } else {
                        x = parent.width > 0 ? targetX : (AppletManager.anchorX - notifCard.width/2)
                    }
                    rebindWhenReady()
                }

                Connections {
                    target: morphBg.parent
                    function onWidthChanged() { morphBg.rebindWhenReady() }
                }

                // ─────────────────────────────────────────────────────────────────
                // TARJETA PRINCIPAL (notifCard)
                // ─────────────────────────────────────────────────────────────────
                Rectangle {
                    id: notifCard

                    width:  320
                    // Alto: mínimo entre el contenido real y 480px (evita salirse de pantalla)
                    height: Math.min(contentLayout.implicitHeight + 36, 880)
                    Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                    radius: 16
                    color:  "transparent"

                    // Reportar dimensiones a AppletManager para el morph del próximo popup
                    Component.onCompleted: { AppletManager.cardWidth = width; AppletManager.cardHeight = height }
                    onWidthChanged:  AppletManager.cardWidth  = width
                    onHeightChanged: AppletManager.cardHeight = height

                    // Bloqueador de clics: evita que los clics dentro del card
                    // lleguen al MouseArea de fondo y cierren el popup
                    MouseArea { anchors.fill: parent; onClicked: {} }

                    // ─────────────────────────────────────────────────────────────
                    // LAYOUT PRINCIPAL (contentLayout)
                    //
                    // ColumnLayout vertical que contiene:
                    //   1. Fila de encabezado (ícono campana + título + botones)
                    //   2. Línea divisora
                    //   3. Área de lista (estado vacío o ScrollView+ListView)
                    //   4. Espaciador inferior
                    //
                    // implicitHeight determina el alto del card.
                    // ─────────────────────────────────────────────────────────────
                    ColumnLayout {
                        id: contentLayout
                        anchors {
                            top:   parent.top;   topMargin:   12
                            left:  parent.left;  leftMargin:  12
                            right: parent.right; rightMargin: 12
                        }
                        spacing: 8

                        // ── FILA DE ENCABEZADO ─────────────────────────────────────
                        // [ícono campana] ["Notificaciones"] [DND] [Limpiar]
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            // Ícono de campana — cambia entre notifications.svg y
                            // notifications-off.svg según el estado DND.
                            // MultiEffect coloriza el SVG (muted en DND, text normal).
                            Image {
                                width:  14;  height: 14
                                Layout.alignment: Qt.AlignVCenter
                                source: Theme.iconsPath + (NotificationStore.doNotDisturb
                                    ? "notifications-off.svg"
                                    : "notifications.svg")
                                sourceSize: Qt.size(14, 14)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization:      1.0
                                    colorizationColor: NotificationStore.doNotDisturb ? Theme.muted : Theme.text
                                }
                            }

                            // Título — fillWidth empuja los botones a la derecha
                            Text {
                                text: I18n.t("applets.notifications.title")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                                Layout.fillWidth: true
                            }

                            // ── Switch DND ─────────────────────────────────────────
                            RowLayout {
                                spacing: 5
                                Layout.alignment: Qt.AlignVCenter

                                Text {
                                    text: I18n.t("applets.notifications.dnd")
                                    color: NotificationStore.doNotDisturb ? Theme.accent : Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                                    Behavior on color { ColorAnimation { duration: 200 } }
                                }

                                Rectangle {
                                    width: 34; height: 18; radius: 9
                                    color: NotificationStore.doNotDisturb
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.75)
                                        : Qt.hsva(Theme.muted.hsvHue,  Theme.muted.hsvSaturation,  Theme.muted.hsvValue,  0.40)
                                    Behavior on color { ColorAnimation { duration: 200 } }

                                    Rectangle {
                                        width: 12; height: 12; radius: 6
                                        color: Theme.text
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: NotificationStore.doNotDisturb ? parent.width - width - 3 : 3
                                        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: NotificationStore.doNotDisturb = !NotificationStore.doNotDisturb
                                    }
                                }
                            }

                            // ── Botón Limpiar (estilo Primario) ────────────────────
                            Rectangle {
                                visible: NotificationStore.model.count > 0
                                height:  22
                                width:   clearLabel.implicitWidth + 16
                                radius:  8
                                scale: clearMa.pressed ? 0.94 : 1
                                Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                                color: clearMa.pressed
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                                    : clearHov.containsMouse
                                      ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                                      : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                                Behavior on color { ColorAnimation { duration: 80 } }

                                Rectangle {
                                    id: clearFlash
                                    anchors.fill: parent; radius: 8
                                    color: Theme.accent; opacity: 0
                                }
                                SequentialAnimation {
                                    id: clearFlashAnim
                                    NumberAnimation { target: clearFlash; property: "opacity"; to: 0.30; duration: 60 }
                                    NumberAnimation { target: clearFlash; property: "opacity"; to: 0;    duration: 180 }
                                }

                                Text {
                                    id: clearLabel
                                    anchors.centerIn: parent
                                    text:  I18n.t("common.actions.clear")
                                    color: Theme.accent
                                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                                }
                                HoverHandler { id: clearHov }
                                MouseArea {
                                    id: clearMa
                                    anchors.fill: parent;  cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        clearFlashAnim.restart()
                                        if (!root.clearingAll) {
                                            root.clearingAll = true
                                            clearAllTimer.start()
                                        }
                                    }
                                }

                                Timer {
                                     id: clearAllTimer
                                     interval: 220 + Math.min(NotificationStore.model.count, 15) * 50 + 60
                                     onTriggered: {
                                         NotificationStore.clearAll()
                                         root.clearingAll = false
                                         // Resetear la altura memoizada para que el estado
                                         // vacío no quede con el tamaño de la lista anterior.
                                         listArea._oneNotifHeight = 90
                                         notifListView.contentY = 0
                                     }
                                 }
                            }
                        }

                        // ── LÍNEA DIVISORA ─────────────────────────────────────────
                        Rectangle {
                            Layout.fillWidth: true
                            height: 1
                            color:  Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                        }

                        // ── ÁREA DE LISTA ──────────────────────────────────────────
                        // Contenedor de altura dinámica:
                        //   sin notifs → 80px (estado vacío centrado)
                        //   con notifs → contentHeight de la lista, cap 388px
                        //   (388px + encabezado + padding ≈ 480px cap del card)
                        ClippingRectangle {
                            id: listArea
                            Layout.fillWidth: true
                            // Altura memorizada con 1 notif, para que el estado vacío no encoja.
                            property real _oneNotifHeight: 90

                            Layout.preferredHeight: NotificationStore.model.count === 0
                                ? _oneNotifHeight
                                : Math.min(notifListView.contentHeight + 4, 588)
                            radius: 10
                            color: "transparent"

                            // ── ESTADO VACÍO ───────────────────────────────────────
                            // Ícono tenue de campana + "Sin notificaciones".
                            // visible solo cuando model.count === 0.
                            Column {
                                anchors.centerIn: parent
                                visible: NotificationStore.model.count === 0
                                spacing: 7
                                Image {
                                    width:  28;  height: 28
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    source: Theme.iconsPath + "notifications.svg"
                                    sourceSize: Qt.size(28, 28)
                                    opacity: 0.22
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization:      1.0
                                        colorizationColor: Theme.text
                                    }
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text:  I18n.t("applets.notifications.empty")
                                    color: Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 12 }
                                }
                            }

                            // ── LISTA CON SCROLL ───────────────────────────────────
                            // ListView es Flickable: ScrollBar adjunto directo (sin wrapper ScrollView).
                            // clip: true recorta el contenido al área visible.
                            ListView {
                                id: notifListView
                                anchors.fill: parent
                                visible:      NotificationStore.model.count > 0
                                model:        NotificationStore.model
                                spacing:      6
                                clip:         true
                                property bool _sbVis: notifSb.size < 1.0

                                onContentHeightChanged: {
                                    if (NotificationStore.model.count === 1)
                                        listArea._oneNotifHeight = contentHeight + 4
                                }
                                add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 250 } }
                                remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 250 } }
                                addDisplaced: Transition { NumberAnimation { property: "y"; duration: 250; easing.type: Easing.OutCubic } }
                                removeDisplaced: Transition { NumberAnimation { property: "y"; duration: 250; easing.type: Easing.OutCubic } }

                                ScrollBar.vertical: ScrollBar {
                                    id: notifSb
                                    policy: ScrollBar.AsNeeded
                                    visible: size < 1.0
                                    anchors.topMargin:    2
                                    anchors.bottomMargin: 2
                                    anchors.rightMargin:  0
                                    contentItem: Rectangle {
                                        implicitWidth: 4
                                        radius:        2
                                        color: Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.5)
                                    }
                                }

                                WheelHandler {
                                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                    target: null
                                    onWheel: event => {
                                        var dy = -event.angleDelta.y * 0.5
                                        notifListView.contentY = Math.max(0, Math.min(
                                            notifListView.contentHeight - notifListView.height,
                                            notifListView.contentY + dy
                                        ))
                                    }
                                }

                                    // ─────────────────────────────────────────────────
                                    // DELEGATE: UNA TARJETA POR NOTIFICACIÓN
                                    // ─────────────────────────────────────────────────
                                    delegate: Rectangle {
                                        id: notifDel
                                        transform: Translate { x: baseCenter + dragX + adjX }

                                        property real baseCenter: 0
                                        property real dragX: 0
                                        property real adjX: {
                                            if (root.draggingListIndex === -1) return 0
                                            if (root.draggingNid === notifDel.itemId) return 0
                                            var dist = Math.abs(notifDel.listIndex - root.draggingListIndex)
                                            var factor = dist === 1 ? 0.35 : 0.0
                                            
                                            var offset = root.draggingOffset * factor
                                            var limit = notifDel.width / 8
                                            if (offset > limit) offset = limit
                                            if (offset < -limit) offset = -limit
                                            return offset
                                        }
                                        
                                        Behavior on adjX {
                                            NumberAnimation { duration: 500; easing.type: Easing.OutElastic; easing.amplitude: 1.0; easing.period: 0.6 }
                                        }
                                        Behavior on dragX {
                                            enabled: typeof dragHandler !== "undefined" && !dragHandler.active
                                            NumberAnimation { duration: 400; easing.type: Easing.OutBack; easing.overshoot: 1.5 }
                                        }

                                        // ── Propiedades cacheadas del modelo ──────────
                                        property int    itemId:        (model && model.notifId !== undefined) ? model.notifId : -1
                                        onItemIdChanged: {
                                            if (typeof notifDel !== "undefined") {
                                                notifDel.dragX = 0
                                            }
                                        }
                                        property bool   clearAnimMode: false   // true cuando se activa desde "Limpiar"
                                        property int    listIndex:     index
                                        property string itemSummary:   (model && model.summary) || ""
                                        property string itemBody:      (model && model.bodyPlain) || ""
                                        property string itemAppName:   (model && model.appName) || ""
                                        property string itemAppIcon:   (model && model.appIcon) || ""
                                        property string itemTimestamp: (model && model.timestamp) || ""
                                        property int    itemUrgency:   (model && model.urgency !== undefined) ? model.urgency : 1
                                        property string itemDefId:     (model && model.defaultIdentifier) || ""
                                        property var    itemBtns:      {
                                            if (!model) return [];
                                            try { return JSON.parse(model.actionButtons || "[]") } catch(e) { return [] }
                                        }
                                        property string itemImgSrc:    (model && model.imgSrc) || ""
                                        property int    itemProgress:  (model && model.progressValue !== undefined) ? model.progressValue : -1
                                        //   ↑ -1 = sin barra de progreso

                                        width:  ListView.view.width - (ListView.view._sbVis ? 12 : 4)
                                        Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                        height: notifItemCol.implicitHeight + 16  // +8px top, +8px bottom

                                        radius: 10
                                        // surface ligeramente más claro que el card principal
                                        color: Qt.hsva(
                                            Theme.surface.hsvHue,
                                            Math.min(1.0, Theme.surface.hsvSaturation),
                                            Math.min(1.0, Theme.surface.hsvValue + 0.07),
                                            0.75)

                                        // Borde accent en urgencia crítica (urgency === 2)
                                        border.color: itemUrgency === 2
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.7)
                                            : "transparent"
                                        border.width: itemUrgency === 2 ? 1 : 0

                                        DragHandler {
                                            id: dragHandler
                                            target: null
                                            xAxis.enabled: true
                                            yAxis.enabled: false

                                            onTranslationChanged: {
                                                var tx = translation.x
                                                var maxDrag = notifDel.width * 1.15
                                                if (tx > maxDrag) tx = maxDrag
                                                if (tx < -maxDrag) tx = -maxDrag

                                                notifDel.dragX = tx
                                                root.draggingOffset = tx
                                            }

                                            onActiveChanged: {
                                                if (active) {
                                                    root.draggingNid = notifDel.itemId
                                                } else {
                                                    root.draggingNid = -1
                                                    root.draggingOffset = 0

                                                    if (Math.abs(notifDel.dragX) > notifDel.width / 8) {
                                                        // Pasó el threshold: terminar de deslizar
                                                        // hacia el lado y luego dismiss.
                                                        var dir = notifDel.dragX > 0 ? 1 : -1
                                                        dismissSwipeAnim.to = dir * notifDel.width
                                                        dismissSwipeAnim.restart()
                                                    } else {
                                                        notifDel.dragX = 0
                                                    }
                                                }
                                            }
                                        }

                                        NumberAnimation {
                                            id: dismissSwipeAnim
                                            target: notifDel
                                            property: "dragX"
                                            duration: 220
                                            easing.type: Easing.OutCubic
                                            onFinished: {
                                                if (!notifDel.clearAnimMode)
                                                    NotificationStore.dismissNotif(notifDel.itemId)
                                            }
                                        }

                                        // Escucha clearingAll → arranca la animación con stagger por índice
                                        Connections {
                                            target: root
                                            function onClearingAllChanged() {
                                                if (root.clearingAll) clearStaggerTimer.start()
                                            }
                                        }
                                        Timer {
                                            id: clearStaggerTimer
                                            interval: notifDel.index * 50
                                            onTriggered: {
                                                notifDel.clearAnimMode = true
                                                dismissSwipeAnim.to = notifDel.width   // siempre desliza a la derecha
                                                dismissSwipeAnim.restart()
                                            }
                                        }

                                        // ── COLUMNA DE CONTENIDO ──────────────────────
                                        // Disposición vertical de todos los elementos:
                                        //   [cabecera] [summary] [body] [imagen] [progreso] [botones]
                                        Column {
                                            id: notifItemCol
                                            opacity: Math.max(0, 1 - (Math.abs(notifDel.dragX) / notifDel.width))
                                            anchors {
                                                left:  parent.left;  leftMargin:  10
                                                right: parent.right; rightMargin: 10
                                                top:   parent.top;   topMargin:   8
                                            }
                                            spacing: 5

                                            // ── FILA DE CABECERA ──────────────────────
                                            // [ícono app] [nombre app ···] [hh:mm] [urgente?] [×]
                                            RowLayout {
                                                width:   parent.width
                                                spacing: 5

                                                // Ícono de la app (16×16)
                                                // Formatos soportados:
                                                //   path absoluto "/..."   → "file:///..."
                                                //   URL "file://..."       → usar tal cual
                                                //   nombre "firefox"       → "image://icon/firefox"
                                                Item {
                                                    readonly property bool bothPresent: notifDel.itemImgSrc !== "" && notifDel.itemAppIcon !== ""
                                                    Layout.preferredWidth:  bothPresent ? 30 : 22
                                                    Layout.preferredHeight: bothPresent ? 30 : 22
                                                    Layout.alignment: Qt.AlignVCenter
                                                    visible: notifDel.itemImgSrc !== "" || notifDel.itemAppIcon !== ""

                                                    // Icono principal (imgSrc si existe, si no appIcon)
                                                    // ClippingRectangle → recorta a radius (Rectangle no lo hace)
                                                    ClippingRectangle {
                                                        width: 22;  height: 22
                                                        x: 0;  y: 0
                                                        radius: 6;  color: "transparent"
                                                        Image {
                                                            anchors.fill: parent
                                                            source: {
                                                                var s = notifDel.itemImgSrc
                                                                if (s !== "") {
                                                                    if (s.startsWith("/")) return "file://" + s
                                                                    return s
                                                                }
                                                                var ic = notifDel.itemAppIcon
                                                                if (!ic || ic === "") return ""
                                                                return NotificationStore.resolveIconUrl(ic)
                                                            }
                                                            sourceSize: Qt.size(22, 22)
                                                            fillMode:   Image.PreserveAspectCrop
                                                            smooth:     true
                                                        }
                                                    }

                                                    // Badge appIcon abajo-der (solo si ambos presentes)
                                                    Rectangle {
                                                        visible: parent.bothPresent
                                                        width: 16;  height: 16
                                                        anchors.right:  parent.right
                                                        anchors.bottom: parent.bottom
                                                        radius: 4;  clip: true
                                                        color:  Theme.surface
                                                        border.color: Qt.rgba(0, 0, 0, 0.35)
                                                        border.width: 1
                                                        Image {
                                                            anchors.fill: parent
                                                            anchors.margins: 1
                                                            source: {
                                                                var ic = notifDel.itemAppIcon
                                                                if (!ic || ic === "") return ""
                                                                return NotificationStore.resolveIconUrl(ic)
                                                            }
                                                            sourceSize: Qt.size(16, 16)
                                                            fillMode:   Image.PreserveAspectFit
                                                            smooth:     true
                                                        }
                                                    }
                                                }

                                                // Nombre de la app
                                                // fillWidth + elide empuja el resto a la derecha
                                                Text {
                                                    Layout.fillWidth: true
                                                    text:  notifDel.itemAppName
                                                    color: Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 12 }
                                                    elide: Text.ElideRight
                                                }

                                                // Badge de urgencia (urgency === 2 crítica, urgency === 0 baja)
                                                Rectangle {
                                                    visible: notifDel.itemUrgency === 2 || notifDel.itemUrgency === 0
                                                    width:   urgText.implicitWidth + 8;  height: 14;  radius: 7
                                                    color: notifDel.itemUrgency === 2
                                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                                                        : Qt.rgba(Theme.muted.r, Theme.muted.g, Theme.muted.b, 0.15)
                                                    border.color: notifDel.itemUrgency === 2 ? Theme.accent : Theme.muted
                                                    border.width: 1
                                                    Text {
                                                        id: urgText
                                                        anchors.centerIn: parent
                                                        text: notifDel.itemUrgency === 2
                                                            ? I18n.t("applets.notifications.urgent")
                                                            : I18n.t("osd.urgency_low")
                                                        color: notifDel.itemUrgency === 2 ? Theme.accent : Theme.muted
                                                        font { family: Theme.fontFamily; pixelSize: 8; bold: true }
                                                    }
                                                }

                                                // Timestamp: hora en que llegó la notificación
                                                Text {
                                                    text:    notifDel.itemTimestamp
                                                    color:   Theme.text
                                                    opacity: 0.65
                                                    font { family: Theme.fontFamily; pixelSize: 10 }
                                                }

                                                // Botón × — llama dismissNotif(id) en el store.
                                                // Eso llama notif.dismiss() por D-Bus y limpia
                                                // el objeto vivo, el listener, y la entrada del modelo.
                                                Item {
                                                    width: 18;  height: 18
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text:  "×";  font.pixelSize: 16
                                                        font.family: Theme.fontFamily
                                                        color: xHov.containsMouse ? Theme.text : Theme.muted
                                                        Behavior on color { ColorAnimation { duration: 80 } }
                                                    }
                                                    HoverHandler { id: xHov }
                                                    MouseArea {
                                                        anchors.fill: parent;  cursorShape: Qt.PointingHandCursor
                                                        onClicked: NotificationStore.dismissNotif(notifDel.itemId)
                                                    }
                                                }
                                            }

                                            // ── SUMMARY (título) ───────────────────────
                                            // Máx 2 líneas con elide al final
                                            Text {
                                                width:   parent.width
                                                visible: notifDel.itemSummary !== ""
                                                text:    notifDel.itemSummary
                                                color:   Theme.text
                                                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                                                wrapMode: Text.WordWrap
                                                maximumLineCount: 2
                                                elide:   Text.ElideRight
                                            }

                                            // ── BODY (texto secundario) ────────────────
                                            // bodyPlain: HTML ya stripeado en NotificationOsd.stripHtml()
                                            // Máx 3 líneas, color más tenue que el summary
                                            Text {
                                                width:   parent.width
                                                visible: notifDel.itemBody !== ""
                                                text:    notifDel.itemBody
                                                color:   Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.72)
                                                font { family: Theme.fontFamily; pixelSize: 11 }
                                                wrapMode: Text.WordWrap
                                                maximumLineCount: 3
                                                elide:   Text.ElideRight
                                            }

                                            // ── BARRA DE PROGRESO ──────────────────────
                                            // Visible solo cuando itemProgress >= 0 (0–100).
                                            // -1 significa "sin progreso" (notif normal).
                                            // Composición: [track gris] [fill accent animado] [xx%]
                                            RowLayout {
                                                visible: notifDel.itemProgress >= 0
                                                width:   parent.width
                                                height:  14
                                                spacing: 6
                                                Item {
                                                    Layout.fillWidth: true
                                                    height: 6
                                                    Layout.alignment: Qt.AlignVCenter
                                                    Rectangle {
                                                        anchors.fill: parent;  radius: 3
                                                        // Track (fondo gris tenue)
                                                        color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                                                        // Fill (relleno accent/success gradiente, animado)
                                                        Rectangle {
                                                            width: parent.width * Math.max(0, Math.min(100, notifDel.itemProgress)) / 100
                                                            height: parent.height;  radius: parent.radius
                                                            gradient: Gradient {
                                                                orientation: Gradient.Horizontal
                                                                GradientStop { position: 0.0; color: Theme.accent }
                                                                GradientStop { position: 1.0; color: Theme.success }
                                                            }
                                                            Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                                        }
                                                    }
                                                }
                                                Text {
                                                    text:  notifDel.itemProgress + "%"
                                                    color: Theme.success
                                                    Layout.alignment: Qt.AlignVCenter
                                                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                }
                                            }

                                            // ── BOTONES DE ACCIÓN ──────────────────────
                                            // Flow: los botones se distribuyen en horizontal
                                            // y wrappean si no caben en una línea.
                                            //
                                            // Tipos:
                                            //   "Abrir" (defaultIdentifier): abre la app/recurso
                                            //   Botones extra (itemBtns[]): acciones específicas
                                            //     ej: "Aceptar", "Rechazar", "Posponer", "Hola", "Chau"
                                            //
                                            // Todos invocan NotificationStore.invokeAction(id, identifier)
                                            // → acts[i].invoke() por D-Bus → limpia la notif del store.
                                            //
                                            // SHADOWING DE "model" EN EL REPEATER:
                                            //   Dentro del Repeater, "model" = itemBtns (el array).
                                            //   Por eso usamos notifDel.itemId (propiedad cacheada)
                                            //   en lugar de model.notifId (inaccesible desde aquí).
                                            Flow {
                                                width:   parent.width
                                                spacing: 5
                                                visible: notifDel.itemBtns.length > 0 || notifDel.itemDefId !== ""

                                                // Botón default ("Abrir") — estilo neutro
                                                Rectangle {
                                                    visible: notifDel.itemDefId !== ""
                                                    height:  22
                                                    width:   openLabel.implicitWidth + 16
                                                    radius:  height / 2
                                                    color: openHov.containsMouse
                                                        ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22)
                                                        : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.09)
                                                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.3)
                                                    border.width: 1
                                                    Behavior on color { ColorAnimation { duration: 80 } }
                                                    Text {
                                                        id: openLabel;  anchors.centerIn: parent
                                                        text: I18n.t("common.actions.open");  color: Theme.text
                                                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                                    }
                                                    HoverHandler { id: openHov }
                                                    MouseArea {
                                                        anchors.fill: parent;  cursorShape: Qt.PointingHandCursor
                                                        onClicked: NotificationStore.invokeAction(notifDel.itemId, notifDel.itemDefId)
                                                    }
                                                }

                                                // Botones extra — estilo accent
                                                // modelData = { text: string, identifier: string }
                                                Repeater {
                                                    model: notifDel.itemBtns  // array JS parseado de JSON string
                                                    delegate: Rectangle {
                                                        height:  22
                                                        width:   extraLabel.implicitWidth + 16
                                                        radius:  height / 2
                                                        color: extraHov.containsMouse
                                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                                                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                                                        border.color: Theme.accent;  border.width: 1
                                                        Behavior on color { ColorAnimation { duration: 80 } }
                                                        Text {
                                                            id: extraLabel;  anchors.centerIn: parent
                                                            text:  modelData.text || ""
                                                            color: Theme.accent
                                                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                                        }
                                                        HoverHandler { id: extraHov }
                                                        MouseArea {
                                                            anchors.fill: parent;  cursorShape: Qt.PointingHandCursor
                                                            // notifDel.itemId: prop cacheada, sin shadowing
                                                            onClicked: NotificationStore.invokeAction(
                                                                notifDel.itemId, modelData.identifier)
                                                        }
                                                    }
                                                }
                                            }
                                            // ── fin Column de contenido de la notif ───────
                                        }
                                        // ── fin Rectangle delegate ─────────────────────────
                                    }
                            // ── fin ListView ───────────────────────────────────────
                            }
                            // ── fin ClippingRectangle listArea ─────────────────────────────
                        }

                        // Espaciador inferior (padding visual debajo de la lista)
                        Item { height: 4 }
                        // ── fin ColumnLayout contentLayout ─────────────────────────────────
                    }
                    // ── fin Rectangle notifCard ─────────────────────────────────────────────
                }
            }
            // ── fin PanelWindow ─────────────────────────────────────────────────────────
        }
        // ── fin LazyLoader ───────────────────────────────────────────────────────────────
    }
}
