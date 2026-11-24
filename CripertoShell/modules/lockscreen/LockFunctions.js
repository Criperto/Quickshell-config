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
    "smooth":     { kind: "math", minArgs: 3, maxArgs: 3, signature: "smooth(edge0, edge1, x)", desc: "Transición hermite suavizada 0..1 entre bordes.", snippet: "smooth(0.2, 0.8, mediaProgress)", eval: _coreEval("smooth") },
    "remapclamp": { kind: "math", minArgs: 5, maxArgs: 5, signature: "remapClamp(v, inMin, inMax, outMin, outMax)", desc: "Mapea y restringe el resultado al rango destino.", snippet: "remapClamp(cpuUsage, 0, 100, 12, 220)", eval: _coreEval("remapclamp") },
    "saw":        { kind: "math", minArgs: 1, maxArgs: 4, signature: "saw(t, [periodo], [min], [max])", desc: "Onda diente de sierra periódica 0..1 o [min, max].", snippet: "saw(time, 2.0, 0, 360)", eval: _coreEval("saw") },
    "triangle":   { kind: "math", minArgs: 1, maxArgs: 4, signature: "triangle(t, [periodo], [min], [max])", desc: "Onda triangular lineal ida y vuelta.", snippet: "triangle(time, 3.0, 0.4, 1.0)", eval: _coreEval("triangle") },
    "pingpong":   { kind: "math", minArgs: 1, maxArgs: 2, signature: "pingpong(t, [longitud])", desc: "Rebote lineal continuo entre 0 y longitud.", snippet: "pingpong(time * 2, 1.0)", eval: _coreEval("pingpong") },
    "stagger":    { kind: "math", minArgs: 4, maxArgs: 4, signature: "stagger(indice, retardo, duracion, t)", desc: "Progreso 0..1 escalonado por índice para ondas.", snippet: "stagger(0, 0.12, 0.35, anim(expanded))", eval: _coreEval("stagger") },
    "ease":       { kind: "math", minArgs: 2, maxArgs: 2, eval: _coreEval("ease") },
    "state": {
        kind: "state",
        minArgs: 1,
        maxArgs: 1,
        signature: "state(nombre)",
        desc: "Lee una variable de estado local del grupo o global.",
        snippet: "state('expanded')",
        eval: function(argNodes, ctx, evaluateFn) {
            var sName = argNodes[0].name || String(evaluateFn(argNodes[0], ctx));
            return ctx.get(sName);
        }
    },
    "prop": {
        kind: "element",
        minArgs: 2,
        maxArgs: 2,
        signature: "prop(alias, propiedad)",
        desc: "Lee reactivamente la propiedad geométrica de otro elemento.",
        snippet: "prop('player_bg', 'width')",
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
                if (eObj && typeof eObj === "object" && Object.prototype.hasOwnProperty.call(eObj, propName)) {
                    return eObj[propName];
                }
            }
            return 0;
        }
    },

    // Funciones Dinámicas / Cinemáticas / Interactivas (gestionadas por drivers)
    "once": { kind: "intro", minArgs: 2, maxArgs: 5, signature: "once(desde, hasta, [ms], [delay], [easing])", desc: "Animación de entrada única al iniciar.", snippet: "once(0, 1, 350, 0, OutCubic)" },
    "intro": { kind: "intro", minArgs: 2, maxArgs: 5, signature: "intro(desde, hasta, [ms], [delay], [easing])", desc: "Alias de once().", snippet: "intro(0, 1, 350)" },
    "hover": { kind: "interactive", minArgs: 1, maxArgs: 4, signature: "hover(reposo, onHover, [ms], [easing])", desc: "Cambia el valor al pasar el cursor encima.", snippet: "hover(1.0, 1.15, 200)" },
    "press": { kind: "interactive", minArgs: 1, maxArgs: 3, signature: "press(reposo, onPress, [ms])", desc: "Cambia el valor al mantener presionado.", snippet: "press(1.0, 0.9)" },
    "toggle": { kind: "interactive", minArgs: 2, maxArgs: 4, signature: "toggle(valA, valB, [ms], [easing])", desc: "Alterna entre dos valores al hacer clic.", snippet: "toggle(0, 180, 250)" },
    "cycle": { kind: "interactive", minArgs: 1, maxArgs: 32, signature: "cycle(v1, v2, ...)", desc: "Recorre una lista de valores con cada clic.", snippet: "cycle(0, 90, 180, 270)" },
    "steptoggle": { kind: "interactive", minArgs: 1, maxArgs: 4, signature: "steptoggle(paso, [max], [ms], [easing])", desc: "Incrementa por pasos con cada clic.", snippet: "steptoggle(45, 360)" },
    "spin": { kind: "kinematic", minArgs: 1, maxArgs: 1, signature: "spin(gradosPorSeg)", desc: "Rotación continua en grados por segundo.", snippet: "spin(45)" },
    "add": { kind: "kinematic", minArgs: 2, maxArgs: 3, signature: "add(paso, intervaloSeg, [easing])", desc: "Incremento periódico discreto.", snippet: "add(6, 1)" },
    "pulse": { kind: "kinematic", minArgs: 2, maxArgs: 4, signature: "pulse(min, max, [periodoSeg], [easing])", desc: "Oscilación suave continua tipo respiración.", snippet: "pulse(0.95, 1.05, 2.5)" },
    "osc": { kind: "kinematic", minArgs: 2, maxArgs: 4, signature: "osc(min, max, [periodoSeg], [easing])", desc: "Oscilación armónica de péndulo.", snippet: "osc(-12, 12, 3)" },
    "wiggle": { kind: "kinematic", minArgs: 2, maxArgs: 2, signature: "wiggle(freq, amp)", desc: "Micro-vibración orgánica multi-frecuencia.", snippet: "wiggle(3, 8)" },
    "battery": { kind: "system", minArgs: 2, maxArgs: 2, signature: "battery(en0, en100)", desc: "Interpola según el nivel de batería.", snippet: "battery(0, 360)" },
    "audiovol": { kind: "system", minArgs: 2, maxArgs: 2, signature: "audiovol(en0, en1)", desc: "Interpola según el volumen maestro.", snippet: "audiovol(0, 100)" },
    "isaudioplaying": { kind: "system", minArgs: 2, maxArgs: 2, signature: "isaudioplaying(siSuena, siNo)", desc: "Alterna valor según reproducción multimedia.", snippet: "isaudioplaying(1.0, 0.4)" },
    "timesecond":  { kind: "system", minArgs: 0, maxArgs: 1, signature: "timeSecond([suave])", desc: "Ángulo (0-360°) del segundero.", snippet: "timeSecond(true)", eval: _coreEval("timesecond") },
    "timeminute":  { kind: "system", minArgs: 0, maxArgs: 1, signature: "timeMinute([suave])", desc: "Ángulo (0-360°) del minutero.", snippet: "timeMinute(true)", eval: _coreEval("timeminute") },
    "timehour":    { kind: "system", minArgs: 0, maxArgs: 1, signature: "timeHour([suave])", desc: "Ángulo (0-360°) del horario 12h.", snippet: "timeHour(true)", eval: _coreEval("timehour") },
    "timehour24":  { kind: "system", minArgs: 0, maxArgs: 1, signature: "timeHour24([suave])", desc: "Ángulo (0-360°) del horario 24h.", snippet: "timeHour24(true)", eval: _coreEval("timehour24") },

    // Funciones de animación avanzada (Fase 4)
    "anim": { kind: "motion", minArgs: 1, maxArgs: 3, signature: "anim(cond, [motion], [delayMs])", desc: "Señal suavizada 0..1 controlada por condición.", snippet: "anim(expanded, springsmooth)" },
    "morph": { kind: "motion", minArgs: 3, maxArgs: 5, signature: "morph(cond, desde, hasta, [motion], [delayMs])", desc: "Interpola suavemente entre dos valores según condición.", snippet: "morph(expanded, 56, 176, springsmooth)" },
    "follow": { kind: "motion", minArgs: 1, maxArgs: 2, signature: "follow(expr, [motion])", desc: "Sigue cualquier fórmula con física de resorte.", snippet: "follow(hasCover ? -32 : -82, springsnappy)" },
    "mix": { kind: "color", minArgs: 3, maxArgs: 3, signature: "mix(colorA, colorB, factor)", desc: "Mezcla dos colores con factor 0..1.", snippet: "mix(text, accent, anim(expanded, spring))" },
    "alpha": { kind: "color", minArgs: 2, maxArgs: 2, signature: "alpha(color, opacidad)", desc: "Aplica transparencia 0..1 a un color semántico o hex.", snippet: "alpha(accent, isHovered ? 0.9 : 0.35)" },
    "lighten": { kind: "color", minArgs: 2, maxArgs: 2, signature: "lighten(color, cantidad)", desc: "Aclara un color hacia blanco (0..1).", snippet: "lighten(accent, 0.25)" },
    "darken": { kind: "color", minArgs: 2, maxArgs: 2, signature: "darken(color, cantidad)", desc: "Oscurece un color hacia negro (0..1).", snippet: "darken(mediaAccent, 0.3)" },
    "spring": { kind: "easing", minArgs: 0, maxArgs: 5, signature: "spring(k, damping, mass, [eps])", desc: "Curva física de resorte personalizado.", snippet: "spring(10, 0.65, 1)" },
    "springsmooth": { kind: "easing", minArgs: 0, maxArgs: 0, signature: "springsmooth", desc: "Preset de resorte sin rebote ultra fluido.", snippet: "springsmooth" },
    "springsoft": { kind: "easing", minArgs: 0, maxArgs: 0, signature: "springsoft", desc: "Preset de resorte suave.", snippet: "springsoft" },
    "springsnappy": { kind: "easing", minArgs: 0, maxArgs: 0, signature: "springsnappy", desc: "Preset de resorte rápido y preciso.", snippet: "springsnappy" },
    "springbouncy": { kind: "easing", minArgs: 0, maxArgs: 0, signature: "springbouncy", desc: "Preset de resorte elástico con rebote.", snippet: "springbouncy" }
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

function getCatalogList() {
    var list = [];
    for (var k in registry) {
        var entry = registry[k];
        if (!entry) continue;
        list.push({
            name: k,
            kind: entry.kind || "math",
            minArgs: entry.minArgs || 0,
            maxArgs: entry.maxArgs || 0,
            signature: entry.signature || (k + "()"),
            desc: entry.desc || "",
            snippet: entry.snippet || (k + "()")
        });
    }
    return list;
}
