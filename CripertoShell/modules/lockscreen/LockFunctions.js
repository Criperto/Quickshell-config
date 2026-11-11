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
    "ease": {
        kind: "math",
        minArgs: 2,
        maxArgs: 2,
        eval: function(argNodes, ctx, evaluateFn) {
            if (!argNodes || argNodes.length < 2) return 0;
            var a0 = argNodes[0];
            var a1 = argNodes[1];
            var easeName = "linear";
            var tVal = 0;
            if (typeof a0.value === "string" || a0.type === "ident" || a0.type === "str") {
                easeName = a0.value || a0.name || "linear";
                tVal = evaluateFn(a1, ctx);
            } else if (typeof a1.value === "string" || a1.type === "ident" || a1.type === "str") {
                easeName = a1.value || a1.name || "linear";
                tVal = evaluateFn(a0, ctx);
            } else {
                var v0 = evaluateFn(a0, ctx);
                if (typeof v0 === "string") {
                    easeName = v0;
                    tVal = evaluateFn(a1, ctx);
                } else {
                    tVal = v0;
                    var v1 = evaluateFn(a1, ctx);
                    easeName = typeof v1 === "string" ? v1 : "linear";
                }
            }
            return evaluateEase(easeName, tVal);
        }
    },
    "prop": {
        kind: "element",
        minArgs: 2,
        maxArgs: 2,
        eval: function(argNodes, ctx, evaluateFn) {
            if (!argNodes || argNodes.length < 2) return 0;
            var alias = argNodes[0].name || String(argNodes[0].value || evaluateFn(argNodes[0], ctx));
            var propName = argNodes[1].name || String(argNodes[1].value || evaluateFn(argNodes[1], ctx));
            if (typeof LockElementRegistry !== "undefined") {
                return LockElementRegistry.readProp(alias, propName);
            }
            if (ctx && ctx.getProp && typeof ctx.getProp === "function") {
                return ctx.getProp(alias, propName);
            }
            if (ctx && ctx.get && typeof ctx.get === "function") {
                var eObj = ctx.get(alias);
                if (eObj && typeof eObj === "object" && eObj[propName] !== undefined) {
                    return eObj[propName];
                }
            }
            if (ctx && ctx[alias] && typeof ctx[alias] === "object" && ctx[alias][propName] !== undefined) {
                return ctx[alias][propName];
            }
            return 0;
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
    "timesecond": {
        kind: "system",
        minArgs: 0,
        maxArgs: 1,
        eval: function(argNodes, ctx, evaluateFn) {
            var smooth = (argNodes && argNodes.length > 0) ? Boolean(evaluateFn(argNodes[0], ctx)) : false;
            var sec = 0, ms = 0;
            if (typeof LockEnv !== "undefined") {
                sec = LockEnv.second;
                ms = smooth ? (LockEnv.millisecond || 0) : 0;
            } else if (ctx && ctx.second !== undefined) {
                sec = Number(ctx.second) || 0;
            } else {
                var d = new Date();
                sec = d.getSeconds();
                ms = smooth ? d.getMilliseconds() : 0;
            }
            return (sec + ms / 1000.0) * 6.0;
        }
    },
    "timeminute": {
        kind: "system",
        minArgs: 0,
        maxArgs: 1,
        eval: function(argNodes, ctx, evaluateFn) {
            var smooth = (argNodes && argNodes.length > 0) ? Boolean(evaluateFn(argNodes[0], ctx)) : false;
            var min = 0, sec = 0;
            if (typeof LockEnv !== "undefined") {
                min = LockEnv.minute;
                sec = smooth ? LockEnv.second : 0;
            } else if (ctx && ctx.minute !== undefined) {
                min = Number(ctx.minute) || 0;
                sec = smooth ? (Number(ctx.second) || 0) : 0;
            } else {
                var d = new Date();
                min = d.getMinutes();
                sec = smooth ? d.getSeconds() : 0;
            }
            return (min + sec / 60.0) * 6.0;
        }
    },
    "timehour": {
        kind: "system",
        minArgs: 0,
        maxArgs: 1,
        eval: function(argNodes, ctx, evaluateFn) {
            var smooth = (argNodes && argNodes.length > 0) ? Boolean(evaluateFn(argNodes[0], ctx)) : false;
            var hr = 0, min = 0, sec = 0;
            if (typeof LockEnv !== "undefined") {
                hr = LockEnv.hour;
                min = smooth ? LockEnv.minute : 0;
                sec = smooth ? LockEnv.second : 0;
            } else if (ctx && ctx.hour !== undefined) {
                hr = Number(ctx.hour) || 0;
                min = smooth ? (Number(ctx.minute) || 0) : 0;
                sec = smooth ? (Number(ctx.second) || 0) : 0;
            } else {
                var d = new Date();
                hr = d.getHours();
                min = smooth ? d.getMinutes() : 0;
                sec = smooth ? d.getSeconds() : 0;
            }
            return ((hr % 12) + min / 60.0 + sec / 3600.0) * 30.0;
        }
    },
    "timehour24": {
        kind: "system",
        minArgs: 0,
        maxArgs: 1,
        eval: function(argNodes, ctx, evaluateFn) {
            var smooth = (argNodes && argNodes.length > 0) ? Boolean(evaluateFn(argNodes[0], ctx)) : false;
            var hr = 0, min = 0, sec = 0;
            if (typeof LockEnv !== "undefined") {
                hr = LockEnv.hour;
                min = smooth ? LockEnv.minute : 0;
                sec = smooth ? LockEnv.second : 0;
            } else if (ctx && ctx.hour !== undefined) {
                hr = Number(ctx.hour) || 0;
                min = smooth ? (Number(ctx.minute) || 0) : 0;
                sec = smooth ? (Number(ctx.second) || 0) : 0;
            } else {
                var d = new Date();
                hr = d.getHours();
                min = smooth ? d.getMinutes() : 0;
                sec = smooth ? d.getSeconds() : 0;
            }
            return (hr + min / 60.0 + sec / 3600.0) * 15.0;
        }
    },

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

function evaluateEase(easingName, t) {
    var name = (easingName || "linear").toLowerCase().replace(/[^a-z]/g, "");
    var x = Math.max(0, Math.min(1, Number(t) || 0));

    if (name === "linear") return x;
    if (name === "inquad") return x * x;
    if (name === "outquad") return 1 - (1 - x) * (1 - x);
    if (name === "inoutquad") return x < 0.5 ? 2 * x * x : 1 - Math.pow(-2 * x + 2, 2) / 2;

    if (name === "incubic") return x * x * x;
    if (name === "outcubic") return 1 - Math.pow(1 - x, 3);
    if (name === "inoutcubic") return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;

    if (name === "inquart") return x * x * x * x;
    if (name === "outquart") return 1 - Math.pow(1 - x, 4);
    if (name === "inoutquart") return x < 0.5 ? 8 * x * x * x * x : 1 - Math.pow(-2 * x + 2, 4) / 2;

    if (name === "inquint") return x * x * x * x * x;
    if (name === "outquint") return 1 - Math.pow(1 - x, 5);
    if (name === "inoutquint") return x < 0.5 ? 16 * x * x * x * x * x : 1 - Math.pow(-2 * x + 2, 5) / 2;

    if (name === "insine") return 1 - Math.cos((x * Math.PI) / 2);
    if (name === "outsine") return Math.sin((x * Math.PI) / 2);
    if (name === "inoutsine") return -(Math.cos(Math.PI * x) - 1) / 2;

    if (name === "inexpo") return x === 0 ? 0 : Math.pow(2, 10 * x - 10);
    if (name === "outexpo") return x === 1 ? 1 : 1 - Math.pow(2, -10 * x);
    if (name === "inoutexpo") return x === 0 ? 0 : x === 1 ? 1 : x < 0.5 ? Math.pow(2, 20 * x - 10) / 2 : (2 - Math.pow(2, -20 * x + 10)) / 2;

    if (name === "incirc") return 1 - Math.sqrt(1 - Math.pow(x, 2));
    if (name === "outcirc") return Math.sqrt(1 - Math.pow(x - 1, 2));
    if (name === "inoutcirc") return x < 0.5 ? (1 - Math.sqrt(1 - Math.pow(2 * x, 2))) / 2 : (Math.sqrt(1 - Math.pow(-2 * x + 2, 2)) + 1) / 2;

    if (name === "inback") {
        var c1 = 1.70158;
        var c3 = c1 + 1;
        return c3 * x * x * x - c1 * x * x;
    }
    if (name === "outback") {
        var c1 = 1.70158;
        var c3 = c1 + 1;
        return 1 + c3 * Math.pow(x - 1, 3) + c1 * Math.pow(x - 1, 2);
    }
    if (name === "inoutback") {
        var c1 = 1.70158;
        var c2 = c1 * 1.525;
        return x < 0.5
            ? (Math.pow(2 * x, 2) * ((c2 + 1) * 2 * x - c2)) / 2
            : (Math.pow(2 * x - 2, 2) * ((c2 + 1) * (x * 2 - 2) + c2) + 2) / 2;
    }

    if (name === "outbounce") {
        var n1 = 7.5625;
        var d1 = 2.75;
        if (x < 1 / d1) {
            return n1 * x * x;
        } else if (x < 2 / d1) {
            return n1 * (x -= 1.5 / d1) * x + 0.75;
        } else if (x < 2.5 / d1) {
            return n1 * (x -= 2.25 / d1) * x + 0.9375;
        } else {
            return n1 * (x -= 2.625 / d1) * x + 0.984375;
        }
    }
    if (name === "inbounce") {
        return 1 - evaluateEase("outbounce", 1 - x);
    }
    if (name === "inoutbounce") {
        return x < 0.5
            ? (1 - evaluateEase("outbounce", 1 - 2 * x)) / 2
            : (1 + evaluateEase("outbounce", 2 * x - 1)) / 2;
    }

    return x;
}
