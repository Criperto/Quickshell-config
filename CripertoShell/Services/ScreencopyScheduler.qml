// ─────────────────────────────────────────────────────────────────────────────
// ScreencopyScheduler.qml — Planificador escalonado a máx. 5 FPS para
// instancias de ScreencopyView en modo snapshot (live: false).
//
// Garantías:
//   • Tope estricto por ventana: >= 200 ms entre capturas (máx. 5 FPS c/u).
//   • Tope global de ancho de banda SHM/compositor: nunca dispara más de
//     1 captura cada minTickIntervalMs (50 ms → máx. 20 capturas/s totales),
//     repartiendo los ticks sin picos incluso con 10+ ventanas abiertas.
//   • En grillas densas (5+ vistas elegibles), reserva cada 4.º turno (~5 FPS)
//     para la vista priorizada (hover/foco) sin dejar de refrescar el resto.
// ─────────────────────────────────────────────────────────────────────────────

import QtQuick

Timer {
    id: root

    // Repeater cuyos delegados exponen:
    //   • readonly property bool canRefresh
    //   • property double lastCaptureMs
    //   • function refreshThumb()
    //   • readonly property bool isPriorityThumb (opcional)
    property var repeater: null

    // Activo únicamente mientras el contenedor está visible y asentado.
    property bool active: false

    // Cadencia objetivo por ventana: 200 ms == 5 FPS máximos.
    property int perWindowIntervalMs: 200

    // Piso entre ticks consecutivos: 50 ms == máximo 20 capturas/s globales.
    property int minTickIntervalMs: 50

    // Margen por jitter del timer para no perder el turno a 5 FPS.
    property int jitterToleranceMs: 15

    property int _rrIdx: 0
    property int _tickCount: 0

    interval: Math.max(root.minTickIntervalMs, root.perWindowIntervalMs)
    repeat: true
    running: root.active

    onActiveChanged: {
        if (!active) {
            _rrIdx = 0
            _tickCount = 0
            interval = Math.max(root.minTickIntervalMs, root.perWindowIntervalMs)
        }
    }

    function _captureItem(item, now) {
        if (!item) return
        item.lastCaptureMs = now
        item.refreshThumb()
    }

    onTriggered: {
        var rep = root.repeater
        var baseInterval = Math.max(root.minTickIntervalMs, root.perWindowIntervalMs)
        if (!rep || rep.count <= 0) {
            if (interval !== baseInterval) interval = baseInterval
            return
        }

        var cnt = rep.count
        var now = Date.now()
        var minAge = Math.max(0, root.perWindowIntervalMs - root.jitterToleranceMs)
        var eligibleCount = 0
        var priorityItem = null

        for (var i = 0; i < cnt; i++) {
            var candidate = rep.itemAt(i)
            if (candidate && candidate.canRefresh) {
                eligibleCount++
                if (candidate.isPriorityThumb && priorityItem === null) {
                    priorityItem = candidate
                }
            }
        }

        if (eligibleCount === 0) {
            if (interval !== baseInterval) interval = baseInterval
            return
        }

        var targetInterval = Math.max(
            root.minTickIntervalMs,
            Math.round(root.perWindowIntervalMs / eligibleCount)
        )
        if (interval !== targetInterval) {
            interval = targetInterval
        }

        root._tickCount++

        if (eligibleCount > 4
            && priorityItem !== null
            && (root._tickCount % 4 === 0)
            && (now - priorityItem.lastCaptureMs >= minAge)) {
            root._captureItem(priorityItem, now)
            return
        }

        for (var tries = 0; tries < cnt; tries++) {
            var idx = (root._rrIdx + tries) % cnt
            var item = rep.itemAt(idx)
            if (item && item.canRefresh && (now - item.lastCaptureMs >= minAge)) {
                root._captureItem(item, now)
                root._rrIdx = (idx + 1) % cnt
                return
            }
        }
    }
}
