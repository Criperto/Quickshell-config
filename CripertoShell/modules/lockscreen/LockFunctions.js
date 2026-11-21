.pragma library
.import "LockExprCore.js" as LockExprCore

/**
 * LockFunctions.js
 * Registro declarativo centralizado de funciones del Lockscreen Expression Engine.
 * Q1: Las funciones se declaran aquí una sola vez; matemáticas, tiempo y easing delegan en LockExprCore.js.
 */

function _coreEval(fn) {
    return function(argNodes, ctx) {
        return LockExprCore.evaluateFnCall(fn, argNodes, ctx);
    };
}

var registry = {
    // Funciones de Flujo / Condicionales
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

    // Matemáticas Puras (delegadas a LockExprCore)
    "clamp":      { kind: "math", minArgs: 3, maxArgs: 3, eval: _coreEval("clamp") },
    "lerp":       { kind: "math", minArgs: 3, maxArgs: 3, eval: _coreEval("lerp") },
    "map":        { kind: "math", minArgs: 5, maxArgs: 5, eval: _coreEval("map") },
    "min":        { kind: "math", minArgs: 2, maxArgs: 2, eval: _coreEval("min") },
    "max":        { kind: "math", minArgs: 2, maxArgs: 2, eval: _coreEval("max") },
    "abs":        { kind: "math", minArgs: 1, maxArgs: 1, eval: _coreEval("abs") },
    "round":      { kind: "math", minArgs: 1, maxArgs: 1, eval: _coreEval("round") },
    "sin":        { kind: "math", minArgs: 1, maxArgs: 2, eval: _coreEval("sin") },
    "cos":        { kind: "math", minArgs: 1, maxArgs: 2, eval: _coreEval("cos") },
    "random":     { kind: "math", minArgs: 2, maxArgs: 3, eval: _coreEval("random") },
    "floor":      { kind: "math", minArgs: 1, maxArgs: 1, eval: _coreEval("floor") },
    "ceil":       { kind: "math", minArgs: 1, maxArgs: 1, eval: _coreEval("ceil") },
    "sqrt":       { kind: "math", minArgs: 1, maxArgs: 1, eval: _coreEval("sqrt") },
    "sign":       { kind: "math", minArgs: 1, maxArgs: 1, eval: _coreEval("sign") },
    "pow":        { kind: "math", minArgs: 2, maxArgs: 2, eval: _coreEval("pow") },
    "mod":        { kind: "math", minArgs: 2, maxArgs: 2, eval: _coreEval("mod") },
    "step":       { kind: "math", minArgs: 2, maxArgs: 2, eval: _coreEval("step") },
    "smoothstep": { kind: "math", minArgs: 3, maxArgs: 3, eval: _coreEval("smoothstep") },
    "ease":       { kind: "math", minArgs: 2, maxArgs: 2, eval: _coreEval("ease") },
    "state": {
        kind: "state",
        minArgs: 1,
        maxArgs: 1,
        eval: function(argNodes, ctx, evaluateFn) {
            var sName = argNodes[0].name || String(evaluateFn(argNodes[0], ctx));
            return ctx.get(sName);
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

    // Funciones Dinámicas / Cinemáticas / Interactivas (gestionadas por drivers)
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
    "timesecond":  { kind: "system", minArgs: 0, maxArgs: 1, eval: _coreEval("timesecond") },
    "timeminute":  { kind: "system", minArgs: 0, maxArgs: 1, eval: _coreEval("timeminute") },
    "timehour":    { kind: "system", minArgs: 0, maxArgs: 1, eval: _coreEval("timehour") },
    "timehour24":  { kind: "system", minArgs: 0, maxArgs: 1, eval: _coreEval("timehour24") },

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
    return LockExprCore.evaluateEase(easingName, t);
}
