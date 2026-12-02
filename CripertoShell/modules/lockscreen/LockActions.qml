pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import CripertoShell 1.0

Item {
    id: actionsRoot

    property var _delayTimers: ({})
    readonly property int _maxDelayTimers: 32

    // Conjunto cerrado de acciones permitidas
    readonly property var _allowedActions: ({
        "set": true,
        "flip": true,
        "inc": true,
        "cyclestate": true,
        "reset": true,
        "delay": true,
        "cancel": true,
        "media": true,
        "fire": true,
        "kblayout": true,
        "notif": true
    })

    // Descompone una cadena de comandos separados por ';' respetando paréntesis y comillas
    function splitCommands(actionStr) {
        if (!actionStr || typeof actionStr !== "string") return []
        var cmds = []
        var cur = ""
        var depth = 0
        var inQuote = false
        var quoteChar = ""

        for (var i = 0; i < actionStr.length; i++) {
            var ch = actionStr[i]
            if ((ch === '"' || ch === "'") && (i === 0 || actionStr[i - 1] !== "\\")) {
                if (!inQuote) {
                    inQuote = true
                    quoteChar = ch
                } else if (quoteChar === ch) {
                    inQuote = false
                    quoteChar = ""
                }
            } else if (!inQuote) {
                if (ch === '(') depth++
                else if (ch === ')') { if (depth > 0) depth-- }
                else if (ch === ';' && depth === 0) {
                    var trimmed = cur.trim()
                    if (trimmed !== "") cmds.push(trimmed)
                    cur = ""
                    continue
                }
            }
            cur += ch
        }
        var last = cur.trim()
        if (last !== "") cmds.push(last)

        if (cmds.length > 16) {
            console.warn("[LockActions] Command list exceeded 16 commands limit (" + cmds.length + "), truncating")
            cmds = cmds.slice(0, 16)
        }
        return cmds
    }

    // Divide argumentos separados por coma ',' respetando paréntesis y comillas
    function splitArgs(argsStr) {
        if (!argsStr || typeof argsStr !== "string") return []
        var args = []
        var cur = ""
        var depth = 0
        var inQuote = false
        var quoteChar = ""

        for (var i = 0; i < argsStr.length; i++) {
            var ch = argsStr[i]
            if ((ch === '"' || ch === "'") && (i === 0 || argsStr[i - 1] !== "\\")) {
                if (!inQuote) {
                    inQuote = true
                    quoteChar = ch
                } else if (quoteChar === ch) {
                    inQuote = false
                    quoteChar = ""
                }
            } else if (!inQuote) {
                if (ch === '(') depth++
                else if (ch === ')') { if (depth > 0) depth-- }
                else if (ch === ',' && depth === 0) {
                    args.push(cur.trim())
                    cur = ""
                    continue
                }
            }
            cur += ch
        }
        var last = cur.trim()
        if (last !== "") args.push(last)
        return args
    }

    function unquote(str) {
        if (!str || typeof str !== "string") return ""
        var s = str.trim()
        if ((s.startsWith('"') && s.endsWith('"')) || (s.startsWith("'") && s.endsWith("'"))) {
            return s.slice(1, -1).trim()
        }
        return s
    }

    function evalValue(str, ctx) {
        if (typeof str === "number") return str
        if (typeof str !== "string") return 0
        var s = str.trim()
        if (/^-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?$/.test(s)) {
            return Number(s)
        }
        var evalCtx = Object.assign({
            scopeId: (ctx && ctx.scopeId) ? ctx.scopeId : "@"
        }, ctx || {})
        try {
            var res = LockExpressionEngine.evalNode(s, evalCtx)
            var num = Number(res)
            return isNaN(num) ? 0 : num
        } catch(e) {
            return 0
        }
    }

    // Gestión de timers delay
    function _createTimer(key) {
        var timerObj = Qt.createQmlObject('
            import QtQuick
            Timer {
                repeat: false
                property string actionToRun: ""
                property var ctxToRun: null
                onTriggered: {
                    if (actionToRun && ctxToRun) {
                        LockActions.run(actionToRun, ctxToRun)
                    }
                }
            }
        ', actionsRoot, "delayTimer_" + String(key).replace(/[^a-zA-Z0-9_]/g, "_"))
        return timerObj
    }

    function scheduleDelay(ms, actionStr, ctx) {
        var currentDepth = (ctx && ctx.depth !== undefined) ? ctx.depth : 0
        if (currentDepth >= 8) {
            console.warn("[LockActions] Delay recursion limit reached (depth >= 8), dropping delayed action")
            return
        }
        var key = (ctx && ctx.elementId ? ctx.elementId : "") + "|" + (ctx && ctx.eventName ? ctx.eventName : "")
        var t = _delayTimers[key]
        if (!t) {
            var activeKeys = Object.keys(_delayTimers)
            if (activeKeys.length >= _maxDelayTimers) {
                var evicted = false
                for (var ek = 0; ek < activeKeys.length; ek++) {
                    var oldT = _delayTimers[activeKeys[ek]]
                    if (oldT && !oldT.running) {
                        oldT.destroy()
                        delete _delayTimers[activeKeys[ek]]
                        evicted = true
                        break
                    }
                }
                if (!evicted) {
                    console.warn("[LockActions] Max active delay timers reached (" + _maxDelayTimers + ")")
                    return
                }
            }
            t = _createTimer(key)
            if (!t) return
            _delayTimers[key] = t
        } else {
            t.stop()
        }
        var minDelay = currentDepth > 0 ? 50 : 0
        t.actionToRun = actionStr
        t.ctxToRun = Object.assign({}, ctx || {}, { depth: currentDepth + 1 })
        t.interval = Math.max(minDelay, ms)
        t.start()
    }

    function cancelDelay(ctx, targetEvent) {
        var elemId = (ctx && ctx.elementId) ? String(ctx.elementId) : ""
        if (targetEvent && targetEvent !== "") {
            var exactKey = elemId + "|" + String(targetEvent)
            var exactT = _delayTimers[exactKey]
            if (exactT && exactT.running) {
                exactT.stop()
                exactT.actionToRun = ""
                exactT.ctxToRun = null
            }
            return
        }
        var prefix = elemId + "|"
        for (var k in _delayTimers) {
            if (k.indexOf(prefix) === 0) {
                var t = _delayTimers[k]
                if (t && t.running) {
                    t.stop()
                    t.actionToRun = ""
                    t.ctxToRun = null
                }
            }
        }
    }

    function cancelAll() {
        for (var k in _delayTimers) {
            var t = _delayTimers[k]
            if (t && t.running) {
                t.stop()
                t.actionToRun = ""
                t.ctxToRun = null
            }
        }
    }

    // Acciones de reproductor multimedia
    function runMediaAction(act) {
        var p = LockEnv.activePlayer
        if (!p) return
        if (act === "play_pause") {
            if (p.canTogglePlaying !== false && typeof p.togglePlaying === "function") {
                p.togglePlaying()
            }
        } else if (act === "next") {
            if (p.canGoNext !== false && typeof p.next === "function") {
                p.next()
            }
        } else if (act === "prev") {
            if (p.canGoPrevious !== false && typeof p.previous === "function") {
                p.previous()
            }
        } else if (act === "shuffle") {
            if (p.shuffleSupported !== false) {
                p.shuffle = !p.shuffle
            }
        } else if (act === "loop") {
            if (p.loopSupported !== false) {
                if (p.loopState === 0 || (typeof MprisLoopState !== "undefined" && p.loopState === MprisLoopState.None)) {
                    p.loopState = (typeof MprisLoopState !== "undefined" ? MprisLoopState.Playlist : 1)
                } else if (p.loopState === 1 || (typeof MprisLoopState !== "undefined" && p.loopState === MprisLoopState.Playlist)) {
                    p.loopState = (typeof MprisLoopState !== "undefined" ? MprisLoopState.Track : 2)
                } else {
                    p.loopState = (typeof MprisLoopState !== "undefined" ? MprisLoopState.None : 0)
                }
            }
        }
    }

    // Acción fire a otro elemento (por alias)
    function fireAction(targetAlias, targetEvent, ctx) {
        var currentDepth = (ctx && ctx.depth !== undefined) ? ctx.depth : 0
        if (currentDepth >= 8) {
            console.warn("[LockActions] Fire recursion loop detected (depth >= 8), terminating chain")
            return
        }

        var st = (typeof LockEnv !== "undefined") ? LockEnv.activeStateRef : null
        var objs = (st && st.objects) ? st.objects : []
        var targetObj = null
        for (var i = 0; i < objs.length; i++) {
            if (objs[i] && objs[i].alias === targetAlias) {
                targetObj = objs[i]
                break
            }
        }
        if (!targetObj && typeof LockElementRegistry !== "undefined" && LockElementRegistry.getElement) {
            var reg = LockElementRegistry.getElement(targetAlias)
            if (reg && reg.objectData) targetObj = reg.objectData
        }

        if (!targetObj) {
            console.warn("[LockActions] fire: Alias not found:", targetAlias)
            return
        }

        if (!targetObj.actions || !targetObj.actions[targetEvent]) {
            return
        }

        var nextCtx = {
            elementId: targetObj.id,
            scopeId: targetObj.groupId || "@",
            eventName: targetEvent,
            depth: currentDepth + 1
        }

        run(targetObj.actions[targetEvent], nextCtx)
    }

    // Ejecución principal de acciones
    function run(actionString, ctx) {
        if (!actionString || typeof actionString !== "string") return
        var trimmed = actionString.trim()
        if (trimmed === "") return

        var effectiveCtx = ctx || { elementId: "", scopeId: "@", eventName: "", depth: 0 }
        var commands = splitCommands(trimmed)

        for (var i = 0; i < commands.length; i++) {
            var cmdStr = commands[i]
            var openParen = cmdStr.indexOf('(')
            var lastParen = cmdStr.lastIndexOf(')')
            var cmdName = ""
            var args = []

            if (openParen !== -1 && lastParen > openParen) {
                cmdName = cmdStr.slice(0, openParen).trim()
                var argsStr = cmdStr.slice(openParen + 1, lastParen).trim()
                args = splitArgs(argsStr)
            } else if (cmdStr === "cancel" || cmdStr === "cancel()") {
                cmdName = "cancel"
                args = []
            } else {
                continue
            }

            if (!_allowedActions[cmdName]) {
                console.warn("[LockActions] Action rejected (not in closed list):", cmdName)
                continue
            }

            var scope = effectiveCtx.scopeId || "@"

            switch (cmdName) {
            case "set":
                if (args.length >= 2) {
                    var sName = unquote(args[0])
                    var sVal = evalValue(args[1], effectiveCtx)
                    LockStateStore.set(sName, sVal, scope)
                }
                break
            case "flip":
                if (args.length >= 1) {
                    var fName = unquote(args[0])
                    LockStateStore.flip(fName, scope)
                }
                break
            case "inc":
                if (args.length >= 1) {
                    var iName = unquote(args[0])
                    var iStep = args.length > 1 ? evalValue(args[1], effectiveCtx) : 1
                    var iMin = (args.length > 2 && args[2] !== "") ? evalValue(args[2], effectiveCtx) : -Infinity
                    var iMax = (args.length > 3 && args[3] !== "") ? evalValue(args[3], effectiveCtx) : Infinity
                    var iWrap = args.length > 4 ? (evalValue(args[4], effectiveCtx) ? 1 : 0) : 0
                    LockStateStore.inc(iName, iStep, iMin, iMax, iWrap, scope)
                }
                break
            case "cyclestate":
                if (args.length >= 2) {
                    var cName = unquote(args[0])
                    var cStates = []
                    for (var ci = 1; ci < args.length; ci++) {
                        cStates.push(evalValue(args[ci], effectiveCtx))
                    }
                    LockStateStore.cyclestate(cName, cStates, scope)
                }
                break
            case "reset":
                var rName = args.length > 0 ? unquote(args[0]) : ""
                LockStateStore.reset(scope, rName)
                break
            case "delay":
                if (args.length >= 2) {
                    var dMs = Math.max(0, evalValue(args[0], effectiveCtx))
                    var dAction = args.slice(1).join(",")
                    scheduleDelay(dMs, dAction, effectiveCtx)
                }
                break
            case "cancel":
                cancelDelay(effectiveCtx, args.length > 0 ? unquote(args[0]) : "")
                break
            case "media":
                if (args.length >= 1) {
                    var mAct = unquote(args[0])
                    runMediaAction(mAct)
                }
                break
            case "fire":
                if (args.length >= 2) {
                    var fireAlias = unquote(args[0])
                    var fireEvent = unquote(args[1])
                    fireAction(fireAlias, fireEvent, effectiveCtx)
                }
                break
            case "kblayout":
                var kbDir = args.length >= 1 ? unquote(args[0]).toLowerCase() : "next"
                if (kbDir === "next" || kbDir === "prev" || /^\d+$/.test(kbDir)) {
                    Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", kbDir])
                }
                break
            case "notif":
                var canDismiss = (typeof LockscreenConfig === "undefined" || LockscreenConfig.allowNotifDismissOnLock === true)
                if (!canDismiss) break
                var nAct = args.length >= 1 ? unquote(args[0]).toLowerCase() : "dismiss"
                if (nAct === "clear_all") {
                    LockEnv.clearLockNotifications()
                } else if (nAct === "dismiss" && effectiveCtx.notifId !== undefined && effectiveCtx.notifId !== null) {
                    LockEnv.dismissLockNotification(effectiveCtx.notifId)
                }
                break
            }
        }
    }

    Component.onDestruction: {
        for (var k in _delayTimers) {
            var t = _delayTimers[k]
            if (t) {
                t.stop()
                t.destroy()
            }
        }
        _delayTimers = ({})
    }
}
