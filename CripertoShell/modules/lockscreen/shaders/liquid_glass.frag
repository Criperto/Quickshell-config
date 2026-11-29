#version 440
// Partes adaptadas de ilyamiro/serpantinum (AGPL-3.0): perfil de bisel, luz de borde, dispersión barata.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float shapeMode;     // 0 = rect analítico, 1 = maskSrc, 2 = círculo/arco, 3 = polígono, 4 = estrella
    float rotationRad;   // rotación en radianes para alinear el espacio de pantalla
    float bezel;         // ancho del borde que refracta, en px
    vec2 itemSize;       // tamaño del item en px
    vec2 screenSize;     // tamaño de la pantalla en px
    vec2 centerPos;      // posición del centro del item en la pantalla (px)
    vec2 lightDir;       // dirección de la luz en pantalla (normalizada)
    vec4 cornerRadii;    // TL, TR, BR, BL en px
    vec4 tintColor;
    float ior;           // índice de refracción (1.5)
    float thickness;     // cuánto desplaza la refracción, en px
    float dispersion;    // separación cromática (0.06)
    float frost;         // radio de blur en px
    float saturation;    // 1.0 = sin cambio
    float tintAmount;    // 0..1
    float rim;           // intensidad del brillo de borde
    float useTintGradient; // 1.0 = tinte desde tintSrc (binding 3), 0.0 = tintColor sólido
    vec4 shapeParams;    // círculo(start, sweep, ratio, 0), poly(sides, radius, 0, 0), star(points, ratio, radius, 0)
};

layout(binding = 1) uniform sampler2D src;
layout(binding = 2) uniform sampler2D maskSrc;
layout(binding = 3) uniform sampler2D tintSrc;

vec2 rotateVec(vec2 v, float angle) {
    float c = cos(angle);
    float s = sin(angle);
    return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

// ── 1. SDF Analítico: Rectángulo con 4 Radios Independientes ─────────────────
float sdRoundedBox4(vec2 p, vec2 b, vec4 r) {
    float rad = (p.x > 0.0) ? ((p.y > 0.0) ? r.z : r.y) : ((p.y > 0.0) ? r.w : r.x);
    vec2 q = abs(p) - b * 0.5 + rad;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - rad;
}

// ── 2. SDF Analítico: Círculo, Elipse, Dona / Anillo y Arco Parcial ──────────
float sdCircleArc(vec2 p, vec2 size, vec4 params) {
    vec2 r = max(vec2(1.0), size * 0.5);
    vec2 q = p / r;
    float rNorm = length(q);
    float dOut = (rNorm - 1.0) * min(r.x, r.y);
    float ratio = params.z;
    float d = (ratio > 0.001) ? max(dOut, -(rNorm - ratio) * min(r.x, r.y)) : dOut;

    float sweepDeg = params.y;
    if (sweepDeg > 0.0 && sweepDeg < 359.99) {
        float a = mod(atan(q.x, -q.y) * 57.2957795, 360.0);
        float start = mod(params.x, 360.0);
        float relA = mod(a - start + 360.0, 360.0);
        if (relA > sweepDeg) {
            float a1 = (params.x - 90.0) * 0.0174532925;
            float a2 = (params.x - 90.0 + sweepDeg) * 0.0174532925;
            vec2 dir1 = vec2(cos(a1), sin(a1));
            vec2 dir2 = vec2(cos(a2), sin(a2));
            float rIn = (ratio > 0.001) ? min(r.x, r.y) * ratio : 0.0;
            float R = min(r.x, r.y);
            float seg1 = length(p - dir1 * clamp(dot(p, dir1), rIn, R));
            float seg2 = length(p - dir2 * clamp(dot(p, dir2), rIn, R));
            d = min(seg1, seg2);
        }
    }
    return d;
}

// ── 3. SDF Analítico: Polígono Regular de N Lados (Vértice a las 12:00) ──────
float sdRegularPolygon(vec2 p, vec2 size, float sides, float cornerRadius) {
    vec2 r = max(vec2(1.0), size * 0.5);
    float R = min(r.x, r.y);
    float n = max(3.0, floor(sides + 0.5));
    float an = 3.14159265 / n;
    vec2 acs = vec2(cos(an), sin(an));
    float a = atan(p.x, -p.y);
    float aShifted = a + an;
    float bn = mod(aShifted + an, 2.0 * an) - an;
    vec2 pw = length(p) * vec2(cos(bn), abs(sin(bn)));
    float cr = max(0.0, cornerRadius);
    pw -= (R - cr) * acs;
    pw.y += clamp(-pw.y, 0.0, (R - cr) * acs.y);
    return length(pw) * sign(pw.x) - cr;
}

// ── 4. SDF Analítico: Estrella de N Puntas y Curvatura ────────────────────────
float sdStar(vec2 p, vec2 size, float points, float ratio, float cornerRadius) {
    vec2 r = max(vec2(1.0), size * 0.5);
    float R = min(r.x, r.y);
    float n = max(3.0, floor(points + 0.5));
    float rat = clamp(ratio, 0.05, 0.95);
    float an = 3.14159265 / n;
    float a = mod(atan(p.x, -p.y), 2.0 * an);
    if (a > an) a = 2.0 * an - a;
    vec2 pw = length(p) * vec2(sin(a), cos(a));
    vec2 A = vec2(0.0, R);
    vec2 B = rat * R * vec2(sin(an), cos(an));
    vec2 e = B - A;
    vec2 w = pw - A;
    vec2 pq = w - e * clamp(dot(w, e) / dot(e, e), 0.0, 1.0);
    float s = -sign(w.x * e.y - w.y * e.x);
    float cr = max(0.0, cornerRadius);
    return length(pq) * s - cr;
}

// Evaluador unificado de SDF para figuras geométricas analíticas
float evalSdf(vec2 p) {
    if (shapeMode < 0.5) {
        return sdRoundedBox4(p, itemSize, cornerRadii);
    } else if (shapeMode > 1.5 && shapeMode < 2.5) {
        return sdCircleArc(p, itemSize, shapeParams);
    } else if (shapeMode > 2.5 && shapeMode < 3.5) {
        return sdRegularPolygon(p, itemSize, shapeParams.x, shapeParams.y);
    } else if (shapeMode > 3.5 && shapeMode < 4.5) {
        return sdStar(p, itemSize, shapeParams.x, shapeParams.y, shapeParams.z);
    }
    return 0.0;
}

vec3 tap(vec2 p, float lod) {
    vec2 screenPos = centerPos + rotateVec(p, rotationRad);
    vec2 screenUV = clamp(screenPos / screenSize, vec2(0.0005), vec2(0.9995));
    return textureLod(src, screenUV, lod).rgb;
}

vec3 blurAt(vec2 p, float lod) {
    if (frost <= 0.01) {
        return tap(p, 0.0);
    }

    // Interleaved Gradient Noise para orientación suave
    float rot = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) * 6.2831853;
    float R = max(frost, 0.2) * 1.5;
    vec3 acc = vec3(0.0);
    float ws = 0.0;

    // 16 muestras en espiral de ángulo áureo (distribución de Vogel) para un desenfoque suave y sin ruido
    for (int i = 0; i < 16; ++i) {
        float fi = float(i) + 0.5;
        float r = sqrt(fi / 16.0);
        float a = fi * 2.39996323 + rot;
        float w = exp(-2.2 * r * r);
        acc += tap(p + vec2(cos(a), sin(a)) * r * R, lod) * w;
        ws += w;
    }
    return acc / ws;
}

void main() {
    vec2 p = qt_TexCoord0 * itemSize - itemSize * 0.5;
    float d = 0.0;
    float cov = 1.0;
    vec2 g = vec2(0.0);
    float t = 0.0;
    float bz = max(bezel, 1.0) * 1.45;
    float om = 0.0;
    float gradLen = 0.0;
    vec3 n = vec3(0.0, 0.0, 1.0);
    float facing = 0.0;
    float backFacing = 0.0;
    float edge = 0.0;
    float darkEdge = 0.0;

    if (shapeMode < 0.5 || shapeMode > 1.5) {
        // ── Modos Analíticos: Rectángulos, Círculos, Polígonos y Estrellas ──
        d = evalSdf(p);
        cov = clamp(0.5 - d, 0.0, 1.0);
        if (cov <= 0.0) {
            fragColor = vec4(0.0);
            return;
        }
        t = max(-d, 0.0);
        om = 1.0 - clamp(t / bz, 0.0, 1.0);
        float om4 = om * om * om * om;
        float slope = min((om * om * om) / pow(max(1.0 - om4, 1e-3), 0.75), 7.0);
        vec2 e = vec2(0.75, 0.0);
        g = vec2(evalSdf(p + e.xy) - evalSdf(p - e.xy),
                 evalSdf(p + e.yx) - evalSdf(p - e.yx));
        g = (length(g) > 1e-4) ? normalize(g) : vec2(0.0, -1.0);
        // Perfil del bisel (squircle convexo): pendiente muy fuerte en el borde, plano en el centro
        n = normalize(vec3(g * slope, 1.0));

        vec2 g_screen = rotateVec(g, rotationRad);
        vec2 lightN = normalize(lightDir);
        float lightDot = dot(g_screen, lightN);
        facing = max(lightDot, 0.0);
        backFacing = max(-lightDot, 0.0);
        edge = exp(-t / 1.2) * (0.2 + 0.8 * facing) + exp(-t / 5.0) * 0.08;
        darkEdge = exp(-t / 1.45) * (0.28 + 0.72 * backFacing) + exp(-t / 5.5) * 0.14;
    } else {
        // ── Modo 1: Máscara Alpha Mipmapped (Textos, Relojes, Iconos) ──────
        cov = textureLod(maskSrc, qt_TexCoord0, 0.0).a;
        if (cov <= 0.001) {
            fragColor = vec4(0.0);
            return;
        }

        float B = max(bezel, 2.0);
        float r1 = B * 0.38;
        float r2 = B * 0.82;
        float lod1 = clamp(log2(max(r1, 1.0)), 0.75, 2.2);
        float lod2 = clamp(log2(max(r2, 1.0)), 1.25, 3.0);
        vec2 dUV = 1.0 / max(itemSize, vec2(1.0));

        vec2 grad = vec2(0.0);
        float sumOut = 0.0;
        for (int k = 0; k < 8; ++k) {
            float a1 = float(k) * 0.78539816; // k * PI / 4
            vec2 dir1 = vec2(cos(a1), sin(a1));
            float s1 = 1.0 - textureLod(maskSrc, qt_TexCoord0 + dir1 * r1 * dUV, lod1).a;
            grad += dir1 * s1 * 0.65;
            sumOut += s1 * 0.65;

            float a2 = (float(k) + 0.5) * 0.78539816; // desfasado 22.5 deg
            vec2 dir2 = vec2(cos(a2), sin(a2));
            float s2 = 1.0 - textureLod(maskSrc, qt_TexCoord0 + dir2 * r2 * dUV, lod2).a;
            grad += dir2 * s2 * 0.35;
            sumOut += s2 * 0.35;
        }

        vec2 gradNorm = grad / 8.0;
        gradLen = length(gradNorm);
        om = clamp((sumOut / 8.0) * 2.0, 0.0, 1.0);
        t = (1.0 - om) * bz;

        // Normal continua sin división por gradLen (sin singularidad ni costura en el centro)
        vec2 nxy = gradNorm * 4.2 * (0.35 + 0.65 * om);
        n = normalize(vec3(nxy, 1.0));

        vec2 g_soft = gradNorm / max(gradLen, 0.12);
        vec2 g_screen = rotateVec(g_soft, rotationRad);
        vec2 lightN = normalize(lightDir);
        float lightDot = dot(g_screen, lightN);
        facing = max(lightDot, 0.0);
        backFacing = max(-lightDot, 0.0);
        float t_s = clamp((gradLen - 0.02) / 0.22, 0.0, 1.0);
        float smooth_g = t_s * t_s * (3.0 - 2.0 * t_s);
        float strokeEdge = smooth_g * pow(om, 1.3);
        edge = strokeEdge * (0.35 + 0.65 * facing) * 1.3;
        darkEdge = smooth_g * pow(om, 1.15) * (0.35 + 0.65 * backFacing) * 1.15;
    }

    vec3 r = refract(vec3(0.0, 0.0, -1.0), n, 1.0 / ior);
    vec2 disp = r.xy / max(-r.z, 0.2) * thickness;

    // LOD adaptativo suave: a bajo frost preserva resolución nativa completa
    float lod = (frost > 0.05) ? clamp(log2(max(frost * 0.65, 1.0)), 0.0, 3.5) : 0.0;
    vec3 col = blurAt(p + disp, lod);

    // Dispersión cromática eficiente (evita 2 pasadas adicionales de 16 taps sobre R y B)
    if (dot(disp, disp) > 0.25 && dispersion > 0.001) {
        if (frost <= 0.01) {
            col.r = tap(p + disp * (1.0 + dispersion), 0.0).r;
            col.b = tap(p + disp * (1.0 - dispersion), 0.0).b;
        } else {
            float dispLod = min(lod + 0.85, 3.5);
            vec2 pr = p + disp * (1.0 + dispersion);
            vec2 pb = p + disp * (1.0 - dispersion);
            float rOff = max(frost, 0.2) * 0.65;
            col.r = (tap(pr + vec2(rOff, 0.0), dispLod).r + tap(pr - vec2(rOff, 0.0), dispLod).r) * 0.5;
            col.b = (tap(pb + vec2(0.0, rOff), dispLod).b + tap(pb - vec2(0.0, rOff), dispLod).b) * 0.5;
        }
    }

    // Adaptación a luminancia de fondo (compresión en fondos claros + borde oscuro de refracción)
    float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
    vec3 envSample = tap(p, 3.5);
    float envLum = dot(envSample, vec3(0.2126, 0.7152, 0.0722));
    float bgLum = mix(l, max(l, envLum), 0.55);
    float bright = smoothstep(0.48, 0.90, bgLum);

    float isTextMode = (shapeMode > 0.5 && shapeMode < 1.5) ? 1.0 : 0.0;
    float smallTextBoost = isTextMode * (1.0 - smoothstep(42.0, 95.0, min(itemSize.x, itemSize.y)));

    float bodyAtten = bright * (0.20 + 0.22 * smallTextBoost);
    col *= (1.0 - bodyAtten);

    float lAdj = dot(col, vec3(0.2126, 0.7152, 0.0722));
    col = mix(vec3(lAdj), col, saturation);
    if (useTintGradient > 0.5) {
        vec4 gSample = texture(tintSrc, qt_TexCoord0);
        vec3 gRgb = (gSample.a > 0.001) ? clamp(gSample.rgb / gSample.a, 0.0, 1.0) : vec3(0.0);
        col = mix(col, gRgb, tintAmount * clamp(gSample.a, 0.0, 1.0));
    } else {
        col = mix(col, tintColor.rgb, tintAmount);
    }

    float adaptiveDarkTint = bright * (0.04 + 0.14 * smallTextBoost);
    col = mix(col, vec3(0.05, 0.06, 0.09), adaptiveDarkTint);

    float darkStrength = bright * (0.34 + 0.16 * smallTextBoost) * clamp(0.45 + 0.55 * rim, 0.45, 1.25);
    col *= (1.0 - clamp(darkEdge * darkStrength, 0.0, 0.60));
    col += edge * rim * (1.0 - 0.15 * bright * smallTextBoost);

    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0) * cov * qt_Opacity;
}
