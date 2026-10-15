.pragma library

/**
 * LockFunctions.js
 * Registro declarativo centralizado de funciones del Lockscreen Expression Engine.
 * Q1: Las funciones se declaran aquí una sola vez con su firma, tipo y evaluación pura.
 */

var registry = {
    // ── Funciones de Flujo / Condicionales ──
    "when": {
        kind: "flow",
        minArgs: 2,
        maxArgs: 5,
        eval: function(argNodes, ctx, evaluateFn) {
            if (!argNodes || argNodes.length < 2) return 0;
            var cond = Boolean(evaluateFn(argNodes[0], ctx));
            if (cond) {
                return evaluateFn(argNodes[1], ctx);
            } else if (argNodes.length >= 3) {
                return evaluateFn(argNodes[2], ctx);
            }
            return 0;
        }
    },
    "if": {
        kind: "flow",
        minArgs: 2,
        maxArgs: 5,
        eval: function(argNodes, ctx, evaluateFn) {
            return registry["when"].eval(argNodes, ctx, evaluateFn);
        }
    },

    // ── Matemáticas Puras ──
    "clamp": {
        kind: "math",
        minArgs: 3,
        maxArgs: 3,
        eval: function(argNodes, ctx, evaluateFn) {
            var v = evaluateFn(argNodes[0], ctx);
            var mn = evaluateFn(argNodes[1], ctx);
            var mx = evaluateFn(argNodes[2], ctx);
            return Math.max(mn, Math.min(mx, v));
        }
    },
    "lerp": {
        kind: "math",
        minArgs: 3,
        maxArgs: 3,
        eval: function(argNodes, ctx, evaluateFn) {
            var a = evaluateFn(argNodes[0], ctx);
            var b = evaluateFn(argNodes[1], ctx);
            var t = evaluateFn(argNodes[2], ctx);
            return a + (b - a) * t;
        }
    },
    "map": {
        kind: "math",
        minArgs: 5,
        maxArgs: 5,
        eval: function(argNodes, ctx, evaluateFn) {
            var val = evaluateFn(argNodes[0], ctx);
            var inMin = evaluateFn(argNodes[1], ctx);
            var inMax = evaluateFn(argNodes[2], ctx);
            var outMin = evaluateFn(argNodes[3], ctx);
            var outMax = evaluateFn(argNodes[4], ctx);
            if (inMax === inMin) return outMin;
            return outMin + (outMax - outMin) * ((val - inMin) / (inMax - inMin));
        }
    },
    "min": {
        kind: "math",
        minArgs: 2,
        maxArgs: 2,
        eval: function(argNodes, ctx, evaluateFn) {
            var a = evaluateFn(argNodes[0], ctx);
            var b = evaluateFn(argNodes[1], ctx);
            return Math.min(a, b);
        }
    },
    "max": {
        kind: "math",
        minArgs: 2,
        maxArgs: 2,
        eval: function(argNodes, ctx, evaluateFn) {
            var a = evaluateFn(argNodes[0], ctx);
            var b = evaluateFn(argNodes[1], ctx);
            return Math.max(a, b);
        }
    },
    "abs": {
        kind: "math",
        minArgs: 1,
        maxArgs: 1,
        eval: function(argNodes, ctx, evaluateFn) {
            return Math.abs(evaluateFn(argNodes[0], ctx));
        }
    },
    "round": {
        kind: "math",
        minArgs: 1,
        maxArgs: 1,
        eval: function(argNodes, ctx, evaluateFn) {
            return Math.round(evaluateFn(argNodes[0], ctx));
        }
    },
    "sin": {
        kind: "math",
        minArgs: 1,
        maxArgs: 2,
        eval: function(argNodes, ctx, evaluateFn) {
            var freq = evaluateFn(argNodes[0], ctx);
            var amp = argNodes.length > 1 ? evaluateFn(argNodes[1], ctx) : 1;
            return Math.sin(freq) * amp;
        }
    },
    "cos": {
        kind: "math",
        minArgs: 1,
        maxArgs: 2,
        eval: function(argNodes, ctx, evaluateFn) {
            var freq = evaluateFn(argNodes[0], ctx);
            var amp = argNodes.length > 1 ? evaluateFn(argNodes[1], ctx) : 1;
            return Math.cos(freq) * amp;
        }
    },
    "random": {
        kind: "math",
        minArgs: 2,
        maxArgs: 3,
        eval: function(argNodes, ctx, evaluateFn) {
            var mn = evaluateFn(argNodes[0], ctx);
            var mx = evaluateFn(argNodes[1], ctx);
            return mn + Math.random() * (mx - mn);
        }
    },

    // ── Funciones Matemáticas Nuevas (Fase 4 & 5) ──
    "floor": {
        kind: "math",
        minArgs: 1,
        maxArgs: 1,
        eval: function(argNodes, ctx, evaluateFn) {
            return Math.floor(evaluateFn(argNodes[0], ctx));
        }
    },
    "ceil": {
        kind: "math",
        minArgs: 1,
        maxArgs: 1,
        eval: function(argNodes, ctx, evaluateFn) {
            return Math.ceil(evaluateFn(argNodes[0], ctx));
        }
    },
    "sqrt": {
        kind: "math",
        minArgs: 1,
        maxArgs: 1,
        eval: function(argNodes, ctx, evaluateFn) {
            return Math.sqrt(evaluateFn(argNodes[0], ctx));
        }
    },
    "sign": {
        kind: "math",
        minArgs: 1,
        maxArgs: 1,
        eval: function(argNodes, ctx, evaluateFn) {
            return Math.sign(evaluateFn(argNodes[0], ctx));
        }
    },
    "pow": {
        kind: "math",
        minArgs: 2,
        maxArgs: 2,
        eval: function(argNodes, ctx, evaluateFn) {
            var b = evaluateFn(argNodes[0], ctx);
            var e = evaluateFn(argNodes[1], ctx);
            return Math.pow(b, e);
        }
    },
    "mod": {
        kind: "math",
        minArgs: 2,
        maxArgs: 2,
        eval: function(argNodes, ctx, evaluateFn) {
            var a = evaluateFn(argNodes[0], ctx);
            var b = evaluateFn(argNodes[1], ctx);
            return b !== 0 ? (a % b) : 0;
        }
    },
    "step": {
        kind: "math",
        minArgs: 2,
        maxArgs: 2,
        eval: function(argNodes, ctx, evaluateFn) {
            var edge = evaluateFn(argNodes[0], ctx);
            var x = evaluateFn(argNodes[1], ctx);
            return x < edge ? 0 : 1;
        }
    },
    "smoothstep": {
        kind: "math",
        minArgs: 3,
        maxArgs: 3,
        eval: function(argNodes, ctx, evaluateFn) {
            var e0 = evaluateFn(argNodes[0], ctx);
            var e1 = evaluateFn(argNodes[1], ctx);
            var x = evaluateFn(argNodes[2], ctx);
            var t = Math.max(0, Math.min(1, (x - e0) / (e1 - e0 || 1)));
            return t * t * (3 - 2 * t);
        }
    },
    "state": {
        kind: "state",
        minArgs: 1,
        maxArgs: 1,
        eval: function(argNodes, ctx, evaluateFn) {
            var sName = argNodes[0].name || String(evaluateFn(argNodes[0], ctx));
            return ctx.get(sName);
        }
    },

    // ── Funciones Dinámicas / Cinemáticas / Interactivas (gestionadas por drivers) ──
    "once": { kind: "intro", minArgs: 2, maxArgs: 5 },
    "intro": { kind: "intro", minArgs: 2, maxArgs: 5 },
    "hover": { kind: "interactive", minArgs: 1, maxArgs: 4 },
    "press": { kind: "interactive", minArgs: 1, maxArgs: 3 },
    "toggle": { kind: "interactive", minArgs: 2, maxArgs: 4 },
    "cycle": { kind: "interactive", minArgs: 1, maxArgs: 32 },
    "steptoggle": { kind: "interactive", minArgs: 1, maxArgs: 2 },
    "spin": { kind: "kinematic", minArgs: 1, maxArgs: 1 },
    "add": { kind: "kinematic", minArgs: 2, maxArgs: 3 },
    "pulse": { kind: "kinematic", minArgs: 2, maxArgs: 4 },
    "osc": { kind: "kinematic", minArgs: 2, maxArgs: 4 },
    "wiggle": { kind: "kinematic", minArgs: 2, maxArgs: 2 },
    "battery": { kind: "system", minArgs: 2, maxArgs: 2 },
    "audiovol": { kind: "system", minArgs: 2, maxArgs: 2 },
    "isaudioplaying": { kind: "system", minArgs: 2, maxArgs: 2 },
    "timesecond": { kind: "system", minArgs: 0, maxArgs: 0 },
    "timeminute": { kind: "system", minArgs: 0, maxArgs: 0 },
    "timehour": { kind: "system", minArgs: 0, maxArgs: 0 },

    // Funciones de animación avanzada (Fase 4)
    "anim": { kind: "motion", minArgs: 1, maxArgs: 3 },
    "follow": { kind: "motion", minArgs: 1, maxArgs: 2 },
    "mix": { kind: "color", minArgs: 3, maxArgs: 3 },
    "spring": { kind: "easing", minArgs: 0, maxArgs: 5 },
    "springsoft": { kind: "easing", minArgs: 0, maxArgs: 0 },
    "springsnappy": { kind: "easing", minArgs: 0, maxArgs: 0 },
    "springbouncy": { kind: "easing", minArgs: 0, maxArgs: 0 }
};

function has(name) {
    if (!name || typeof name !== "string") return false;
    return registry[name.toLowerCase()] !== undefined;
}

function get(name) {
    if (!name || typeof name !== "string") return null;
    return registry[name.toLowerCase()] || null;
}

function evalFunction(name, argNodes, ctx, evaluateFn) {
    var entry = get(name);
    if (entry && typeof entry.eval === "function") {
        return entry.eval(argNodes, ctx, evaluateFn);
    }
    return argNodes && argNodes.length > 0 ? evaluateFn(argNodes[0], ctx) : 0;
}

function getKnownMap() {
    var map = {};
    for (var k in registry) {
        map[k] = 1;
    }
    return map;
}
