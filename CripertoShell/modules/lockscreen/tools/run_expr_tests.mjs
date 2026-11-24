import fs from "fs";
import path from "path";
import vm from "vm";
import { fileURLToPath } from "url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const casesPath = path.resolve(__dirname, "expr_cases.json");
const cases = JSON.parse(fs.readFileSync(casesPath, "utf8"));

const corePath = path.resolve(__dirname, "../LockExprCore.js");
let hasCore = fs.existsSync(corePath);

let core = null;
if (hasCore) {
    let code = fs.readFileSync(corePath, "utf8");
    code = code.replace(/^\s*\.pragma\s+library\s*$/m, "// .pragma library");
    const sandbox = {
        console,
        Math,
        Number,
        String,
        Boolean,
        Array,
        Object,
        RegExp,
        parseInt,
        parseFloat,
        isNaN,
        isFinite,
        Map,
        Set
    };
    vm.createContext(sandbox);
    vm.runInContext(code, sandbox, { filename: corePath });
    core = sandbox;
}

// Emulador legacy para T1.1 que replica exactamente el comportamiento de LockExpressionEngine.qml
const legacy = {
    _reParse: /^([a-zA-Z_$][a-zA-Z0-9_$]*)\s*\((.*)\)$/,
    parse(str) {
        if (!str || typeof str !== "string") return null;
        const s = str.trim();
        const match = s.match(this._reParse);
        if (!match) return null;
        const fnName = match[1].toLowerCase();
        const rawArgs = match[2];
        const args = [];
        let depth = 0;
        let cur = "";
        for (let i = 0; i < rawArgs.length; i++) {
            const c = rawArgs[i];
            if (c === '(') { depth++; cur += c; }
            else if (c === ')') { depth--; cur += c; }
            else if (c === ',' && depth === 0) {
                args.push(cur.trim());
                cur = "";
            } else {
                cur += c;
            }
        }
        if (cur.trim() !== "") args.push(cur.trim());
        return { fn: fnName, rawArgs, args };
    },
    evalMath(s, currentVal) {
        if (!s || typeof s !== "string") return currentVal;
        const str = s.trim();
        if (/^\+=\s*([\d.]+)$/.test(str)) return currentVal + parseFloat(str.replace("+=", ""));
        if (/^-=\s*([\d.]+)$/.test(str)) return currentVal - parseFloat(str.replace("-=", ""));
        if (/^\*=\s*([\d.]+)$/.test(str)) return currentVal * parseFloat(str.replace("*=", ""));
        if (/^\/=\s*([\d.]+)$/.test(str)) return currentVal / parseFloat(str.replace("/=", ""));
        if (str.startsWith("+")) return currentVal + parseFloat(str.substring(1));
        if (str.startsWith("*")) return currentVal * parseFloat(str.substring(1));
        if (str.startsWith("/")) return currentVal / parseFloat(str.substring(1));
        if (str.startsWith("-") && !/^-\d/.test(str)) return currentVal - parseFloat(str.substring(1));

        const infixMatch = str.match(/^([-\d.]+)\s*([-+*\/])\s*([\d.]+)$/);
        if (infixMatch) {
            const a = parseFloat(infixMatch[1]);
            const op = infixMatch[2];
            const b = parseFloat(infixMatch[3]);
            if (!isNaN(a) && !isNaN(b)) {
                if (op === "+") return a + b;
                if (op === "-") return a - b;
                if (op === "*") return a * b;
                if (op === "/" && b !== 0) return a / b;
            }
        }
        const raw = parseFloat(str);
        return isNaN(raw) ? currentVal : raw;
    },
    evalCondition(condStr, ctx) {
        if (!condStr || typeof condStr !== "string") return false;
        let s = condStr.trim();
        if (s === "true" || s === "1") return true;
        if (s === "false" || s === "0") return false;
        const getV = (k, def) => (ctx && ctx[k] !== undefined ? ctx[k] : def);
        let replaced = s
            .replace(/\bhasMedia\b/g, getV("hasMedia", false) ? "true" : "false")
            .replace(/\bisPlaying\b/g, getV("isPlaying", false) ? "true" : "false")
            .replace(/\bhasCover\b/g, getV("hasCover", false) ? "true" : "false")
            .replace(/\bisCharging\b/g, getV("isCharging", false) ? "true" : "false")
            .replace(/\bhasBattery\b/g, getV("hasBattery", true) ? "true" : "false")
            .replace(/\bbattery\b/g, String(getV("battery", 85)))
            .replace(/\bisCapsLock\b/g, getV("isCapsLock", false) ? "true" : "false")
            .replace(/\bisWrongPassword\b/g, getV("isWrongPassword", false) ? "true" : "false");

        const testStr = replaced.replace(/\btrue\b/g, "1").replace(/\bfalse\b/g, "0");
        if (!/^[\d.\s\(\)\+\-\*\/\%\!\&\|\=\<\>]+$/.test(testStr)) {
            return false;
        }
        try {
            return Boolean(new Function("return Boolean(" + replaced + ")")());
        } catch {
            return false;
        }
    },
    evalNode(nodeOrStr, ctx) {
        if (typeof nodeOrStr === "number") return nodeOrStr;
        if (!nodeOrStr || typeof nodeOrStr !== "string") return 0;
        let s = nodeOrStr.trim();
        if (s === "") return 0;
        if (s.indexOf("baseValue") !== -1 && ctx && ctx.baseValue !== undefined) {
            s = s.replace(/\bbaseValue\b/g, String(ctx.baseValue));
        }
        if (s === "battery") return ctx && ctx.battery !== undefined ? ctx.battery : 85;
        if (s === "hasCover") return ctx && ctx.hasCover ? 1 : 0;
        if (s === "hasMedia") return ctx && ctx.hasMedia ? 1 : 0;
        if (s === "isPlaying") return ctx && ctx.isPlaying ? 1 : 0;

        const p = this.parse(s);
        if (!p) {
            return this.evalMath(s, ctx && ctx.baseValue !== undefined ? ctx.baseValue : 0);
        }
        const fn = p.fn;
        const args = p.args;
        if (fn === "when" || fn === "if") {
            const cond = this.evalCondition(args[0], ctx);
            return cond ? this.evalNode(args[1], ctx) : (args.length > 2 ? this.evalNode(args[2], ctx) : 0);
        }
        if (fn === "clamp") {
            const v = args.length > 0 ? this.evalNode(args[0], ctx) : 0;
            const mn = args.length > 1 ? this.evalNode(args[1], ctx) : 0;
            const mx = args.length > 2 ? this.evalNode(args[2], ctx) : 1;
            return Math.max(mn, Math.min(mx, v));
        }
        if (fn === "lerp") {
            const a = args.length > 0 ? this.evalNode(args[0], ctx) : 0;
            const b = args.length > 1 ? this.evalNode(args[1], ctx) : 1;
            const t = args.length > 2 ? this.evalNode(args[2], ctx) : 0.5;
            return a + (b - a) * t;
        }
        if (fn === "map") {
            const mv = args.length > 0 ? this.evalNode(args[0], ctx) : 0;
            const imn = args.length > 1 ? this.evalNode(args[1], ctx) : 0;
            const imx = args.length > 2 ? this.evalNode(args[2], ctx) : 100;
            const omn = args.length > 3 ? this.evalNode(args[3], ctx) : 0;
            const omx = args.length > 4 ? this.evalNode(args[4], ctx) : 1;
            if (imx === imn) return omn;
            return omn + (omx - omn) * ((mv - imn) / (imx - imn));
        }
        if (fn === "min") {
            const a = args.length > 0 ? this.evalNode(args[0], ctx) : 0;
            const b = args.length > 1 ? this.evalNode(args[1], ctx) : 0;
            return Math.min(a, b);
        }
        if (fn === "max") {
            const a = args.length > 0 ? this.evalNode(args[0], ctx) : 0;
            const b = args.length > 1 ? this.evalNode(args[1], ctx) : 0;
            return Math.max(a, b);
        }
        if (fn === "abs") return Math.abs(args.length > 0 ? this.evalNode(args[0], ctx) : 0);
        if (fn === "round") return Math.round(args.length > 0 ? this.evalNode(args[0], ctx) : 0);
        if (fn === "cos") {
            const f = args.length > 0 ? this.evalNode(args[0], ctx) : 0;
            const amp = args.length > 1 ? this.evalNode(args[1], ctx) : 1;
            return Math.cos(f) * amp;
        }
        return this.evalMath(s, 0);
    }
};

let passed = 0;
let knownFails = 0;
let unexpectedFails = 0;

console.log(`\n=== Ejecutando runner de expresiones (${hasCore ? "LockExprCore.js" : "Legacy Baseline Simulation"}) ===\n`);

for (const c of cases) {
    let result;
    let success = false;
    try {
        if (hasCore && core.evaluate) {
            if (c.type === "condition") {
                result = core.evalCondition ? core.evalCondition(c.expr, c.context) : core.evaluate(core.parse(c.expr), core.makeContext(c.context));
                success = Boolean(result) === Boolean(c.expected);
            } else if (c.type === "node") {
                result = core.evalNode ? core.evalNode(c.expr, c.context) : core.evaluate(core.parse(c.expr), core.makeContext(c.context));
                if (typeof c.expected === "number") {
                    success = Math.abs(Number(result) - Number(c.expected)) < 1e-5;
                } else {
                    success = result === c.expected;
                }
            } else if (c.type === "parse") {
                const parsed = core.parse(c.expr);
                const argsCount = parsed ? (parsed.args ? parsed.args.length : 0) : 0;
                let lastArg = parsed && parsed.args && parsed.args.length > 0 ? parsed.args[parsed.args.length - 1] : null;
                let lastArgStr = lastArg ? (lastArg.type === "str" ? `"${lastArg.value}"` : String(lastArg.value ?? lastArg)) : null;
                success = (argsCount === c.expectedArgsCount) && (!c.expectedLastArg || lastArgStr === c.expectedLastArg);
                result = `argsCount=${argsCount}, lastArg=${lastArgStr}`;
            }
        } else {
            // Modo baseline legacy
            if (c.type === "condition") {
                result = legacy.evalCondition(c.expr, c.context);
                success = Boolean(result) === Boolean(c.expected);
            } else if (c.type === "node") {
                if (c.expr.startsWith("+") || c.expr.startsWith("-") || c.expr.startsWith("*") || c.expr.startsWith("/")) {
                    result = legacy.evalMath(c.expr, c.currentVal !== undefined ? c.currentVal : (c.context.baseValue || 0));
                } else {
                    result = legacy.evalNode(c.expr, c.context);
                }
                if (typeof c.expected === "number") {
                    success = Math.abs(Number(result) - Number(c.expected)) < 1e-5;
                } else {
                    success = result === c.expected;
                }
            } else if (c.type === "parse") {
                const parsed = legacy.parse(c.expr);
                const argsCount = parsed ? (parsed.args ? parsed.args.length : 0) : 0;
                const lastArg = parsed && parsed.args && parsed.args.length > 0 ? parsed.args[parsed.args.length - 1] : null;
                success = (argsCount === c.expectedArgsCount) && (!c.expectedLastArg || lastArg === c.expectedLastArg);
                result = `argsCount=${argsCount}, lastArg=${lastArg}`;
            }
        }
    } catch (err) {
        result = `ERROR: ${err.message}`;
        success = false;
    }

    if (success) {
        passed++;
        console.log(`  ✓ [PASS] ${c.id}: ${c.expr}`);
    } else if (c.knownFail) {
        knownFails++;
        console.log(`  ⚠ [KNOWN_FAIL] ${c.id}: ${c.expr} -> Obtenido: ${result}, Esperado: ${c.expected}`);
    } else {
        unexpectedFails++;
        console.error(`  ✗ [FAIL] ${c.id}: ${c.expr} -> Obtenido: ${result}, Esperado: ${c.expected}`);
    }
}

console.log("\n=== Ejecutando pruebas de seguridad, parseWithError y sanitización ===\n");

const sanitizerPath = path.resolve(__dirname, "../PresetSanitizer.js");
if (fs.existsSync(sanitizerPath)) {
    let sanCode = fs.readFileSync(sanitizerPath, "utf8").replace(/^\s*\.pragma\s+library\s*$/m, "// .pragma library");
    const sanSandbox = { console, RegExp, Array, Object, String };
    vm.createContext(sanSandbox);
    vm.runInContext(sanCode, sanSandbox, { filename: sanitizerPath });

    const nameTests = [
        ["por_defecto_liquid", true],
        ["mi-preset_2", true],
        ["default", true],
        ["../etc/passwd", false],
        ["a/b", false],
        ["foo..bar", false],
        ["a|e rm -rf ~", false],
        ["bad;cmd", false],
        ["-flag", false],
        [".hidden", false],
        ["x".repeat(65), false],
        ["", false]
    ];
    for (const [nm, exp] of nameTests) {
        const got = sanSandbox.isValidPresetName(nm);
        if (got === exp) {
            passed++;
            console.log(`  ✓ [PASS] sanitizer_name: ${JSON.stringify(nm)} -> ${got}`);
        } else {
            unexpectedFails++;
            console.error(`  ✗ [FAIL] sanitizer_name: ${JSON.stringify(nm)} -> Obtenido: ${got}, Esperado: ${exp}`);
        }
    }
}

const fnPath = path.resolve(__dirname, "../LockFunctions.js");
if (fs.existsSync(fnPath) && core) {
    let fnCode = fs.readFileSync(fnPath, "utf8")
        .replace(/^\s*\.pragma\s+library\s*$/m, "// .pragma library")
        .replace(/^\s*\.import\s+.*$/gm, "");
    const fnSandbox = { console, LockExprCore: core, Object, String, RegExp };
    vm.createContext(fnSandbox);
    vm.runInContext(fnCode, fnSandbox, { filename: fnPath });
    for (const fnName of ["morph", "springsmooth", "when", "clamp", "mix", "remapclamp", "saw", "triangle", "pingpong", "stagger", "smooth"]) {
        if (fnSandbox.has(fnName)) {
            passed++;
            console.log(`  ✓ [PASS] lockfunctions_has: ${fnName}`);
        } else {
            unexpectedFails++;
            console.error(`  ✗ [FAIL] lockfunctions_has: falta '${fnName}'`);
        }
    }
}

if (core && core.parseWithError) {
    const syntaxCases = [
        ["lerp(1, 2", false],
        ["10 20", false],
        ["\"unclosed", false],
        ["a @ b", false],
        ["__proto__", false],
        ["(".repeat(40) + "1" + ")".repeat(40), false],
        ["1 + ".repeat(200) + "1", false],
        ["hasCover ? -32 : -82", true],
        ["morph(expanded, 56, 176, springsmooth)", true]
    ];
    for (const [expr, expValid] of syntaxCases) {
        const res = core.parseWithError(expr);
        const isValid = Boolean(res && res.ast && !res.error);
        if (isValid === expValid) {
            passed++;
            console.log(`  ✓ [PASS] parseWithError: ${expr.slice(0, 36)} -> valid=${isValid}${res.error ? " (" + res.error + ")" : ""}`);
        } else {
            unexpectedFails++;
            console.error(`  ✗ [FAIL] parseWithError: ${expr.slice(0, 36)} -> Obtenido valid=${isValid} (${res && res.error}), Esperado=${expValid}`);
        }
    }
}

console.log("\n------------------------------------------------------------");
console.log(`Resumen: ${passed} pasados, ${knownFails} fallos conocidos esperados, ${unexpectedFails} fallos inesperados.`);
console.log("------------------------------------------------------------\n");

if (unexpectedFails > 0) {
    process.exit(1);
} else {
    process.exit(0);
}
