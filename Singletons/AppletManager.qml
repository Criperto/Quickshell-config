// ─────────────────────────────────────────────────────────────────────────────
// AppletManager.qml  —  Singleton de control de popups
//
// DISEÑO ESCALABLE:
// Un único string `current` indica qué popup está abierto.
// Cada popup se activa con:   LazyLoader { active: AppletManager.current === "minombre" }
// Para agregar un popup nuevo solo necesitás:
//   1. Crear el componente (e.g. BluetoothOsd.qml)
//   2. En su LazyLoader: active: AppletManager.current === "bluetooth"
//   3. En el panel: onClicked: AppletManager.toggle("bluetooth", p.x, modelData)
//   No hay que tocar AppletManager ni ningún otro archivo existente.
// ─────────────────────────────────────────────────────────────────────────────
//
// ─────────────────────────────────────────────────────────────────────────────
// LÓGICA DE POSICIONAMIENTO BAJO ICONO  —  guía completa
// ─────────────────────────────────────────────────────────────────────────────
// Los applets se centran horizontalmente bajo el icono que los abrió, en lugar
// de quedar pegados a un borde fijo de la pantalla. La lógica es uniforme:
// funciona en cualquier resolución, ultrawide y multimonitor con ratios mixtos.
//
// ── 1. CAPTURA DE POSICIÓN (en MainPanel.qml) ────────────────────────────────
// Cada icono activador es un Rectangle con un MouseArea. En el onClicked:
//
//     onClicked: {
//         var p = miIcono.mapToItem(null, miIcono.width/2, 0)
//         AppletManager.toggle("nombre", p.x, modelData)
//     }
//
//   - mapToItem(null, w/2, 0) convierte el centro horizontal del icono a
//     coordenadas del root del scene graph (= el PanelWindow del monitor).
//   - p.x queda en [0, screen.width] del monitor donde está el icono.
//   - modelData = ShellScreen del Variants { model: Quickshell.screens } —
//     identifica el monitor para que el applet renderice solo ahí.
//   - Usar id explícito (miIcono.mapToItem) en vez de parent.mapToItem evita
//     ambigüedades de scope cuando el MouseArea está anidado.
//
// ── 2. ESTADO CENTRAL (este archivo) ─────────────────────────────────────────
// Cuatro pares de propiedades mantienen estado actual + previo (para morph):
//
//     current/previous         — nombres de applet
//     cardWidth/cardHeight     — tamaño del card actual (lo reporta el applet)
//     prevCardWidth/Height     — tamaño del card anterior
//     anchorX/prevAnchorX      — X centro del icono actual/anterior
//     anchorScreen/prev*       — ShellScreen actual/anterior
//
// toggle(name, x, screen):
//   - Si current === name → cierra todo (reset a 0/null).
//   - Si no → mueve actuales a prev*, asigna nuevos, dispara lingerTimer (16ms).
//   El linger mantiene el applet anterior 1 frame para que el morphBg arranque
//   con su tamaño/posición previa antes de animar al nuevo.
//
// ── 3. POSICIONAMIENTO EN CADA APPLET ────────────────────────────────────────
// El PanelWindow del applet:
//
//     screen: AppletManager.anchorScreen ?? Quickshell.screens[0]
//
//     readonly property real _sideMargin: 8
//     function clampX(rawX, w) {
//         return Math.max(_sideMargin,
//                Math.min(width - w - _sideMargin, rawX))
//     }
//
//     // Durante linger este applet es "previous"; AppletManager.anchorX ya
//     // cambió al nuevo. Leer prevAnchorX para no animar a la X equivocada.
//     readonly property real effectiveAnchorX:
//         AppletManager.current === "miNombre"
//             ? AppletManager.anchorX
//             : AppletManager.prevAnchorX
//
// El morphBg y el card del applet usan posición X manual (NO anchors lateral):
//
//     anchors.top: parent.top
//     anchors.topMargin: ... + 5
//
// CRÍTICO: targetX usa myCard.width (estático), NO width (que en morphBg está
// animando entre prev y card). Si dependés de width animado, x recalcula
// durante la anim → "rebote" visible. Con card.width estático, x va directo
// al destino mientras width hace su anim independiente.
//
//     readonly property real targetX: {
//         var w = myCard.width                     // ← width FINAL del card
//         var raw = miWindow.effectiveAnchorX - w/2
//         if (parent.width <= 0) return raw        // sin clamp aún
//         return miWindow.clampX(raw, w)
//     }
//     x: targetX
//     Behavior on x { enabled: !skipAnim; NumberAnimation { duration: 260 } }
//
// El CARD no tiene Behavior on x — fade-in opacity 240ms cubre cualquier salto
// al estabilizar parent.width. Solo morphBg anima posición.
//
// ── 4. MORPH ENTRE APPLETS (solo morphBg) ────────────────────────────────────
//
// PROBLEMA: PanelWindow.width arranca en 0 hasta que Wayland le asigna tamaño.
// Si declarás `x: targetX` y asignás `x = ...` manual en Component.onCompleted,
// rompés el binding → x queda estático. Y si dejás Behaviors activos durante
// init, el cambio 0→clamp anima como "viene de la izquierda".
//
// SOLUCIÓN: skipAnim=true durante init, set valores manuales sin anim, y
// rebindear DESPUÉS de que parent.width estabilice. Si hay popup previo
// (warm), habilitar anim ANTES de rebindear → Behaviors animan prev→target.
// Si es cold, rebindear sin anim y habilitar para futuros cambios.
//
//     property bool skipAnim: true
//     property bool _rebound:  false
//
//     function rebindWhenReady() {
//         if (_rebound || parent.width <= 0) return
//         _rebound = true
//         var hasPrev = AppletManager.prevAnchorX > 0
//                     && AppletManager.prevAnchorScreen === AppletManager.anchorScreen
//         if (hasPrev) {
//             skipAnim = false   // anim PRIMERO → bindings disparan animación
//             width  = Qt.binding(function() { return myCard.width  })
//             height = Qt.binding(function() { return myCard.height })
//             x      = Qt.binding(function() { return morphBg.targetX })
//         } else {
//             width  = Qt.binding(function() { return myCard.width  })
//             height = Qt.binding(function() { return myCard.height })
//             x      = Qt.binding(function() { return morphBg.targetX })
//             skipAnim = false   // habilitar para futuros cambios, sin anim inicial
//         }
//     }
//
//     Component.onCompleted: {
//         width  = AppletManager.prevCardWidth  > 0 ? AppletManager.prevCardWidth  : myCard.width
//         height = AppletManager.prevCardHeight > 0 ? AppletManager.prevCardHeight : myCard.height
//         var sameScreen = AppletManager.prevAnchorScreen === AppletManager.anchorScreen
//         if (AppletManager.prevAnchorX > 0 && sameScreen) {
//             x = AppletManager.prevAnchorX - width/2   // arranca bajo icono ANTERIOR
//         } else {
//             x = parent.width > 0 ? targetX : (AppletManager.anchorX - width/2)
//         }
//         rebindWhenReady()
//     }
//
//     Connections {
//         target: morphBg.parent
//         function onWidthChanged() { morphBg.rebindWhenReady() }
//     }
//
// El card NO necesita rebindWhenReady — tiene opacity:0 con fade-in 240ms,
// no se ve durante init. Su x es binding plano, sin Behavior.
//
// ── 5. MULTIMONITOR ──────────────────────────────────────────────────────────
//   - Cada monitor tiene su MainPanel (Variants { model: Quickshell.screens }).
//   - anchorX siempre es relativo al PanelWindow del monitor del icono.
//   - PanelWindow.screen del applet limita render al monitor activador.
//   - sameScreen = false → no morfa posición (saltaría entre monitores), aparece
//     directo en target.
//
// ── 6. CHECKLIST PARA AGREGAR UN APPLET NUEVO ────────────────────────────────
//   [ ] LazyLoader { active: current === "X" || previous === "X" }
//   [ ] PanelWindow.screen = anchorScreen ?? Quickshell.screens[0]
//   [ ] _sideMargin, clampX(), effectiveAnchorX en el PanelWindow
//   [ ] morphBg: skipAnim:true + Timer 50ms + x:targetX + Behaviors gateados
//   [ ] morphBg.Component.onCompleted: width/height/x con prevAnchorX+sameScreen
//   [ ] card: _readyX:false + Timer 50ms + x:targetX + Behavior gateado
//   [ ] card reporta width/height a AppletManager.cardWidth/cardHeight
//   [ ] En MainPanel: onClicked usa mapToItem(null, w/2, 0).x + modelData
// ─────────────────────────────────────────────────────────────────────────────

pragma Singleton
import Quickshell
import QtQuick
import quickshell 1.0
Singleton {

    // Nombre del popup actualmente visible.
    // "" significa que ningún popup está abierto.
    // Valores conocidos: "calendar", "wifi"
    // (agregá los tuyos sin modificar este archivo)
    property string current:  ""

    // Popup anterior — se mantiene activo 1 frame para evitar el parpadeo
    // entre que el viejo se destruye y el nuevo aparece con su morphBg.
    property string previous: ""

    // Dimensiones del card activo — cada popup las actualiza al abrirse.
    property int cardWidth:  0
    property int cardHeight: 0

    // Dimensiones del popup anterior — usadas por morphBg para arrancar la animación.
    property int prevCardWidth:  0
    property int prevCardHeight: 0

    // Centro X global (relativo al PanelWindow del monitor) del icono activador.
    // Los applets usan este valor para centrarse debajo del icono.
    property real anchorX:     0
    property real prevAnchorX: 0

    // Pantalla del icono activador (multimonitor).
    property var anchorScreen:     null
    property var prevAnchorScreen: null

    readonly property bool barAtBottom: BarStyleConfig.barPosition === "bottom"

    // Offset extra cuando autoHide=true (reserva espacio para barra oculta)
    readonly property int barOffset: BarStyleConfig.autoHide ? BarStyleConfig.barHeight : 0

    // Aliases direccionales — cada applet usa el que corresponde a su borde
    readonly property int barTopOffset:    barAtBottom ? 0 : barOffset
    readonly property int barBottomOffset: barAtBottom ? barOffset : 0

    // Libera el popup "linger" tras 1 frame
    Timer {
        id: lingerTimer
        interval: 16
        repeat:   false
        onTriggered: previous = ""
    }

    // Abre un popup por nombre.
    // x: centro global del icono activador (mapToItem(null, w/2, 0).x)
    // screen: ShellScreen del monitor del icono
    function open(name, x, screen) {
        prevCardWidth    = cardWidth
        prevCardHeight   = cardHeight
        prevAnchorX      = anchorX
        prevAnchorScreen = anchorScreen
        previous         = current
        // CRÍTICO: setear coords ANTES de current. Cuando current dispara el
        // LazyLoader del nuevo applet, anchorX/anchorScreen ya deben estar
        // correctos — sino el binding x:targetX evalúa con valor viejo.
        anchorX          = x !== undefined ? x : 0
        anchorScreen     = screen !== undefined ? screen : null
        current          = name
        lingerTimer.restart()
    }

    // Cierra cualquier popup abierto.
    function close() {
        previous         = ""
        current          = ""
        cardWidth        = 0
        cardHeight       = 0
        prevCardWidth    = 0
        prevCardHeight   = 0
        anchorX          = 0
        prevAnchorX      = 0
        anchorScreen     = null
        prevAnchorScreen = null
    }

    // Alterna un popup: guarda dimensiones previas antes de cambiar.
    function toggle(name, x, screen) {
        if (current === name) {
            previous         = ""
            current          = ""
            cardWidth        = 0
            cardHeight       = 0
            prevCardWidth    = 0
            prevCardHeight   = 0
            anchorX          = 0
            prevAnchorX      = 0
            anchorScreen     = null
            prevAnchorScreen = null
        } else {
            prevCardWidth    = cardWidth
            prevCardHeight   = cardHeight
            prevAnchorX      = anchorX
            prevAnchorScreen = anchorScreen
            previous         = current
            // CRÍTICO: setear coords ANTES de current. Sino LazyLoader instancia
            // applet con anchorX viejo → x:targetX evalúa mal → "viene de X=0".
            anchorX          = x !== undefined ? x : 0
            anchorScreen     = screen !== undefined ? screen : null
            current          = name
            lingerTimer.restart()
        }
    }

    // Devuelve true si el popup dado está actualmente visible.
    function isOpen(name) {
        return current === name
    }

    // Calcula la posición X centrando el applet bajo el icono (anchorX).
    // Solo se aplica un desplazamiento si el applet fuera a quedar recortado por los bordes de la pantalla.
    function calcX(anchorX, cardW, screenW, sideMargin) {
        if (!screenW) screenW = 1920
        var raw = anchorX - cardW / 2
        return Math.max(sideMargin, Math.min(screenW - cardW - sideMargin, raw))
    }

    // ── REGISTRO DE ANCLAS DE BOTÓN ─────────────────────────────────────────
    // Cada ícono del MainPanel se registra acá al arrancar. triggerByName
    // simula el click del botón: busca instancia visible (preferencia primary
    // screen), calcula mapToItem(null, w/2, 0).x y llama toggle(name, x, screen).
    // Permite IPC: qs ipc call panel volume → mismo efecto que click del ícono.
    property var _anchors: ({})

    function registerAnchor(name, item, screen) {
        if (!_anchors[name]) _anchors[name] = []
        _anchors[name].push({ item: item, screen: screen })
    }

    function unregisterAnchor(name, item) {
        if (!_anchors[name]) return
        _anchors[name] = _anchors[name].filter(function(a) { return a.item !== item })
    }

    function triggerByName(name) {
        var list = _anchors[name] || []
        if (list.length === 0) return false
        var primary = Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
        var entry = list.find(function(a) {
            return a.item && a.item.visible && a.item.width > 0 && a.screen === primary
        }) || list.find(function(a) {
            return a.item && a.item.visible && a.item.width > 0
        })
        if (!entry) return false
        var item = entry.item
        var p = item.mapToItem(null, item.width / 2, 0)
        toggle(name, p.x, entry.screen)
        return true
    }
}
