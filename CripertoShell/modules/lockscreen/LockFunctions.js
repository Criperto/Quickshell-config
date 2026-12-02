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
        signature: "when(cond, ifTrue, [ifFalse])",
        desc: "Evaluates ifTrue when cond is true, otherwise ifFalse.",
        snippet: "when(isPlaying, 1.0, 0.4)",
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
        signature: "if(cond, ifTrue, [ifFalse])",
        desc: "Alias of when().",
        snippet: "if(hasMedia, 100, 0)",
        eval: function(argNodes, ctx, evaluateFn) {
            return registry["when"].eval(argNodes, ctx, evaluateFn);
        }
    },
    "whentext": {
        kind: "text",
        minArgs: 2,
        maxArgs: 3,
        signature: "whenText(cond, ifTrue, [ifFalse])",
        desc: "Returns a string based on condition.",
        snippet: "whenText(isCapsLock, '⇪ Caps Lock', '')",
        eval: _coreEval("whentext")
    },
    "join": {
        kind: "text",
        minArgs: 2,
        maxArgs: 16,
        signature: "join(sep, part1, part2, ...)",
        desc: "Joins non-empty text segments with a separator.",
        snippet: "join(' · ', $WRONG_PASS, $PAM_MSG, $CAPSLOCK)",
        eval: _coreEval("join")
    },
    "firstnonempty": {
        kind: "text",
        minArgs: 1,
        maxArgs: 16,
        signature: "firstNonEmpty(a, b, ...)",
        desc: "Returns the first non-empty text value.",
        snippet: "firstNonEmpty($WRONG_PASS, $PAM_MSG, $CAPSLOCK)",
        eval: _coreEval("firstnonempty")
    },
    "plural": {
        kind: "text",
        minArgs: 3,
        maxArgs: 3,
        signature: "plural(n, singular, pluralText)",
        desc: "Selects singular or plural label for count n.",
        snippet: "plural(notifCount, '1 notification', notifCount + ' notifications')",
        eval: _coreEval("plural")
    },

    // Matemáticas Puras (delegadas a LockExprCore)
    "clamp":      { kind: "math", minArgs: 3, maxArgs: 3, signature: "clamp(val, min, max)", desc: "Clamps val between min and max.", snippet: "clamp(audioPeak * 1.4, 0.2, 1.0)", eval: _coreEval("clamp") },
    "lerp":       { kind: "math", minArgs: 3, maxArgs: 3, signature: "lerp(a, b, t)", desc: "Linearly interpolates between a and b by t (0..1).", snippet: "lerp(0.95, 1.35, audioPeak)", eval: _coreEval("lerp") },
    "map":        { kind: "math", minArgs: 5, maxArgs: 5, signature: "map(v, inMin, inMax, outMin, outMax)", desc: "Maps v from [inMin, inMax] to [outMin, outMax].", snippet: "map(battery, 0, 100, 10, 200)", eval: _coreEval("map") },
    "min":        { kind: "math", minArgs: 2, maxArgs: 2, signature: "min(a, b)", desc: "Returns the smaller of a and b.", snippet: "min(screenW, 420)", eval: _coreEval("min") },
    "max":        { kind: "math", minArgs: 2, maxArgs: 2, signature: "max(a, b)", desc: "Returns the larger of a and b.", snippet: "max(24, audioPeak * 120)", eval: _coreEval("max") },
    "abs":        { kind: "math", minArgs: 1, maxArgs: 1, signature: "abs(x)", desc: "Returns the absolute value of x.", snippet: "abs(sin(t))", eval: _coreEval("abs") },
    "round":      { kind: "math", minArgs: 1, maxArgs: 1, signature: "round(x)", desc: "Rounds x to the nearest integer.", snippet: "round(cpuUsage)", eval: _coreEval("round") },
    "sin":        { kind: "math", minArgs: 1, maxArgs: 2, signature: "sin(angleRad, [amp])", desc: "Sine wave multiplied by optional amplitude.", snippet: "sin(time * 2) * 12", eval: _coreEval("sin") },
    "cos":        { kind: "math", minArgs: 1, maxArgs: 2, signature: "cos(angleRad, [amp])", desc: "Cosine wave multiplied by optional amplitude.", snippet: "cos(time * 2) * 12", eval: _coreEval("cos") },
    "random":     { kind: "math", minArgs: 2, maxArgs: 3, signature: "random(min, max, [intervalSec])", desc: "Random value in [min, max], refreshed every intervalSec.", snippet: "random(-8, 8, 1.5)", eval: _coreEval("random") },
    "floor":      { kind: "math", minArgs: 1, maxArgs: 1, signature: "floor(x)", desc: "Rounds x down to the nearest integer.", snippet: "floor(mediaPosition)", eval: _coreEval("floor") },
    "ceil":       { kind: "math", minArgs: 1, maxArgs: 1, signature: "ceil(x)", desc: "Rounds x up to the nearest integer.", snippet: "ceil(cpuUsage)", eval: _coreEval("ceil") },
    "sqrt":       { kind: "math", minArgs: 1, maxArgs: 1, signature: "sqrt(x)", desc: "Square root of x (clamped >= 0).", snippet: "sqrt(audioPeak) * 100", eval: _coreEval("sqrt") },
    "sign":       { kind: "math", minArgs: 1, maxArgs: 1, signature: "sign(x)", desc: "Returns -1, 0, or 1 based on the sign of x.", snippet: "sign(sin(t))", eval: _coreEval("sign") },
    "pow":        { kind: "math", minArgs: 2, maxArgs: 2, signature: "pow(base, exp)", desc: "Raises base to the power of exp.", snippet: "pow(audioPeak, 2) * 100", eval: _coreEval("pow") },
    "mod":        { kind: "math", minArgs: 2, maxArgs: 2, signature: "mod(a, b)", desc: "Remainder of a divided by b.", snippet: "mod(second, 10)", eval: _coreEval("mod") },
    "step":       { kind: "math", minArgs: 2, maxArgs: 2, signature: "step(edge, x)", desc: "Returns 0 if x < edge, otherwise 1.", snippet: "step(0.5, mediaProgress)", eval: _coreEval("step") },
    "smoothstep": { kind: "math", minArgs: 3, maxArgs: 3, signature: "smoothstep(edge0, edge1, x)", desc: "Smooth 0..1 Hermite interpolation between edges.", snippet: "smoothstep(0.1, 0.9, mediaProgress)", eval: _coreEval("smoothstep") },
    "smooth":     { kind: "math", minArgs: 3, maxArgs: 3, signature: "smooth(edge0, edge1, x)", desc: "Smoothed 0..1 Hermite transition between edges.", snippet: "smooth(0.2, 0.8, mediaProgress)", eval: _coreEval("smooth") },
    "remapclamp": { kind: "math", minArgs: 5, maxArgs: 5, signature: "remapClamp(v, inMin, inMax, outMin, outMax)", desc: "Maps and clamps the result to the target range.", snippet: "remapClamp(cpuUsage, 0, 100, 12, 220)", eval: _coreEval("remapclamp") },
    "saw":        { kind: "math", minArgs: 1, maxArgs: 4, signature: "saw(t, [period], [min], [max])", desc: "Periodic sawtooth wave 0..1 or [min, max].", snippet: "saw(time, 2.0, 0, 360)", eval: _coreEval("saw") },
    "triangle":   { kind: "math", minArgs: 1, maxArgs: 4, signature: "triangle(t, [period], [min], [max])", desc: "Linear back-and-forth triangle wave.", snippet: "triangle(time, 3.0, 0.4, 1.0)", eval: _coreEval("triangle") },
    "pingpong":   { kind: "math", minArgs: 1, maxArgs: 2, signature: "pingpong(t, [length])", desc: "Continuous linear bounce between 0 and length.", snippet: "pingpong(time * 2, 1.0)", eval: _coreEval("pingpong") },
    "stagger":    { kind: "math", minArgs: 4, maxArgs: 4, signature: "stagger(index, delay, duration, t)", desc: "Index-staggered 0..1 progress for waves.", snippet: "stagger(0, 0.12, 0.35, anim(expanded))", eval: _coreEval("stagger") },
    "ease":       { kind: "math", minArgs: 2, maxArgs: 2, signature: "ease(curve, t)", desc: "Applies a named easing curve to progress t (0..1).", snippet: "ease('OutCubic', mediaProgress)", eval: _coreEval("ease") },
    "state": {
        kind: "state",
        minArgs: 1,
        maxArgs: 1,
        signature: "state(name)",
        desc: "Reads a local group or global state variable.",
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
        signature: "prop(alias, property)",
        desc: "Reactively reads a geometric property of another element.",
        snippet: "prop('player_bg', 'width')",
        eval: function(argNodes, ctx, evaluateFn) {
            if (!argNodes || argNodes.length < 2) return 0;
            var alias = argNodes[0].name || String(argNodes[0].value || evaluateFn(argNodes[0], ctx));
            var propName = argNodes[1].name || String(argNodes[1].value || evaluateFn(argNodes[1], ctx));
            if (ctx && ctx.engineRef && typeof ctx.engineRef.readElementProp === "function") {
                var sName = (ctx && ctx.rawCtx && ctx.rawCtx.screenName) ? ctx.rawCtx.screenName : ((ctx && ctx.screenName) ? ctx.screenName : "");
                return ctx.engineRef.readElementProp(alias, propName, sName);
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
    "once": { kind: "intro", minArgs: 2, maxArgs: 5, signature: "once(from, to, [ms], [delay], [easing])", desc: "One-time entrance animation on start.", snippet: "once(0, 1, 350, 0, OutCubic)" },
    "intro": { kind: "intro", minArgs: 2, maxArgs: 5, signature: "intro(from, to, [ms], [delay], [easing])", desc: "Alias of once().", snippet: "intro(0, 1, 350)" },
    "hover": { kind: "interactive", minArgs: 1, maxArgs: 4, signature: "hover(rest, onHover, [ms], [easing])", desc: "Changes value when hovering over the element.", snippet: "hover(1.0, 1.15, 200)" },
    "press": { kind: "interactive", minArgs: 1, maxArgs: 3, signature: "press(rest, onPress, [ms])", desc: "Changes value while held pressed.", snippet: "press(1.0, 0.9)" },
    "toggle": { kind: "interactive", minArgs: 2, maxArgs: 4, signature: "toggle(valA, valB, [ms], [easing])", desc: "Toggles between two values on click.", snippet: "toggle(0, 180, 250)" },
    "cycle": { kind: "interactive", minArgs: 1, maxArgs: 32, signature: "cycle(v1, v2, ...)", desc: "Cycles through a list of values on each click.", snippet: "cycle(0, 90, 180, 270)" },
    "steptoggle": { kind: "interactive", minArgs: 1, maxArgs: 4, signature: "steptoggle(step, [max], [ms], [easing])", desc: "Increments by step on each click.", snippet: "steptoggle(45, 360)" },
    "spin": { kind: "kinematic", minArgs: 1, maxArgs: 1, signature: "spin(degPerSec)", desc: "Continuous rotation in degrees per second.", snippet: "spin(45)" },
    "add": { kind: "kinematic", minArgs: 2, maxArgs: 3, signature: "add(step, intervalSec, [easing])", desc: "Periodic discrete increment.", snippet: "add(6, 1)" },
    "pulse": { kind: "kinematic", minArgs: 2, maxArgs: 4, signature: "pulse(min, max, [periodSec], [easing])", desc: "Smooth continuous breathing oscillation.", snippet: "pulse(0.95, 1.05, 2.5)" },
    "osc": { kind: "kinematic", minArgs: 2, maxArgs: 4, signature: "osc(min, max, [periodSec], [easing])", desc: "Harmonic pendulum oscillation.", snippet: "osc(-12, 12, 3)" },
    "wiggle": { kind: "kinematic", minArgs: 2, maxArgs: 2, signature: "wiggle(freq, amp)", desc: "Organic multi-frequency micro-vibration.", snippet: "wiggle(3, 8)" },
    "battery": { kind: "system", minArgs: 2, maxArgs: 2, signature: "battery(at0, at100)", desc: "Interpolates according to battery level.", snippet: "battery(0, 360)" },
    "audiovol": { kind: "system", minArgs: 2, maxArgs: 2, signature: "audiovol(at0, at1)", desc: "Interpolates according to master volume.", snippet: "audiovol(0, 100)" },
    "audioband": { kind: "system", minArgs: 1, maxArgs: 3, signature: "audioBand(band, [min], [max])", desc: "Frequency spectrum band (0-15) mapped to [min, max].", snippet: "audioBand(0, 10, 140)", eval: _coreEval("audioband") },
    "isaudioplaying": { kind: "system", minArgs: 2, maxArgs: 2, signature: "isaudioplaying(ifPlaying, ifNot)", desc: "Switches value based on media playback.", snippet: "isaudioplaying(1.0, 0.4)" },
    "timesecond":  { kind: "system", minArgs: 0, maxArgs: 1, signature: "timeSecond([smooth])", desc: "Second hand angle (0-360°).", snippet: "timeSecond(true)", eval: _coreEval("timesecond") },
    "timeminute":  { kind: "system", minArgs: 0, maxArgs: 1, signature: "timeMinute([smooth])", desc: "Minute hand angle (0-360°).", snippet: "timeMinute(true)", eval: _coreEval("timeminute") },
    "timehour":    { kind: "system", minArgs: 0, maxArgs: 1, signature: "timeHour([smooth])", desc: "12h hour hand angle (0-360°).", snippet: "timeHour(true)", eval: _coreEval("timehour") },
    "timehour24":  { kind: "system", minArgs: 0, maxArgs: 1, signature: "timeHour24([smooth])", desc: "24h hour hand angle (0-360°).", snippet: "timeHour24(true)", eval: _coreEval("timehour24") },

    // Funciones de animación avanzada (Fase 4)
    "anim": { kind: "motion", minArgs: 1, maxArgs: 3, signature: "anim(cond, [motion], [delayMs])", desc: "Smoothed 0..1 signal driven by a condition.", snippet: "anim(expanded, springsmooth)" },
    "morph": { kind: "motion", minArgs: 3, maxArgs: 5, signature: "morph(cond, from, to, [motion], [delayMs])", desc: "Smoothly interpolates between two values by condition.", snippet: "morph(expanded, 56, 176, springsmooth)" },
    "follow": { kind: "motion", minArgs: 1, maxArgs: 2, signature: "follow(expr, [motion])", desc: "Follows any formula with spring physics.", snippet: "follow(hasCover ? -32 : -82, springsnappy)" },
    "mix": { kind: "color", minArgs: 3, maxArgs: 3, signature: "mix(colorA, colorB, factor)", desc: "Blends two colors by factor 0..1.", snippet: "mix(text, accent, anim(expanded, spring))" },
    "alpha": { kind: "color", minArgs: 2, maxArgs: 2, signature: "alpha(color, opacity)", desc: "Applies 0..1 opacity to a semantic or hex color.", snippet: "alpha(accent, isHovered ? 0.9 : 0.35)" },
    "lighten": { kind: "color", minArgs: 2, maxArgs: 2, signature: "lighten(color, amount)", desc: "Lightens a color toward white (0..1).", snippet: "lighten(accent, 0.25)" },
    "darken": { kind: "color", minArgs: 2, maxArgs: 2, signature: "darken(color, amount)", desc: "Darkens a color toward black (0..1).", snippet: "darken(mediaAccent, 0.3)" },
    "spring": { kind: "easing", minArgs: 0, maxArgs: 5, signature: "spring(k, damping, mass, [eps])", desc: "Custom physical spring curve.", snippet: "spring(10, 0.65, 1)" },
    "springsmooth": { kind: "easing", minArgs: 0, maxArgs: 0, signature: "springsmooth", desc: "Ultra-smooth no-overshoot spring preset.", snippet: "springsmooth" },
    "springsoft": { kind: "easing", minArgs: 0, maxArgs: 0, signature: "springsoft", desc: "Soft spring preset.", snippet: "springsoft" },
    "springsnappy": { kind: "easing", minArgs: 0, maxArgs: 0, signature: "springsnappy", desc: "Fast, snappy spring preset.", snippet: "springsnappy" },
    "springbouncy": { kind: "easing", minArgs: 0, maxArgs: 0, signature: "springbouncy", desc: "Elastic bouncy spring preset.", snippet: "springbouncy" }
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
