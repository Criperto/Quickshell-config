#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float shapeMode;     // 0 = sdf rectangular analítico, 1 = máscara alpha (sampler2D maskSrc)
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
    float _pad;
};

layout(binding = 1) uniform sampler2D src;
layout(binding = 2) uniform sampler2D maskSrc;

vec2 rotateVec(vec2 v, float angle) {
    float c = cos(angle);
    float s = sin(angle);
    return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

float sdRoundedBox4(vec2 p, vec2 b, vec4 r) {
    float rad = (p.x > 0.0) ? ((p.y > 0.0) ? r.z : r.y) : ((p.y > 0.0) ? r.w : r.x);
    vec2 q = abs(p) - b * 0.5 + rad;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - rad;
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
    float om = 0.0;
    float gradLen = 0.0;

    if (shapeMode < 0.5) {
        // Modo 0: SDF Rectangular analítico
        d = sdRoundedBox4(p, itemSize, cornerRadii);
        cov = clamp(0.5 - d, 0.0, 1.0);
        if (cov <= 0.0) {
            fragColor = vec4(0.0);
            return;
        }
        t = max(-d, 0.0);
        om = 1.0 - clamp(t / max(bezel, 1.0), 0.0, 1.0);
        vec2 e = vec2(0.75, 0.0);
        g = vec2(sdRoundedBox4(p + e.xy, itemSize, cornerRadii) - sdRoundedBox4(p - e.xy, itemSize, cornerRadii),
                 sdRoundedBox4(p + e.yx, itemSize, cornerRadii) - sdRoundedBox4(p - e.yx, itemSize, cornerRadii));
        g = (length(g) > 1e-4) ? normalize(g) : vec2(0.0, -1.0);
    } else {
        // Modo 1: Máscara Alpha (Texto, Polígonos, Formas arbitrarias, Iconos)
        vec4 maskSample = texture(maskSrc, qt_TexCoord0);
        cov = maskSample.a;
        if (cov <= 0.001) {
            fragColor = vec4(0.0);
            return;
        }

        // Integral radial simétrica adaptada para trazos finos (glifos de texto ~6-16px) y figuras
        float B = max(bezel, 2.0);
        float r0 = 1.0;
        float r1 = clamp(B * 0.35, 2.0, 5.0);
        float r2 = clamp(B * 0.75, 3.5, 9.0);

        vec2 dUV = 1.0 / itemSize;
        float aRight = texture(maskSrc, qt_TexCoord0 + vec2(r0 * dUV.x, 0.0)).a;
        float aLeft  = texture(maskSrc, qt_TexCoord0 - vec2(r0 * dUV.x, 0.0)).a;
        float aDown  = texture(maskSrc, qt_TexCoord0 + vec2(0.0, r0 * dUV.y)).a;
        float aUp    = texture(maskSrc, qt_TexCoord0 - vec2(0.0, r0 * dUV.y)).a;

        float aR1 = texture(maskSrc, qt_TexCoord0 + vec2(r1 * dUV.x, 0.0)).a;
        float aL1 = texture(maskSrc, qt_TexCoord0 - vec2(r1 * dUV.x, 0.0)).a;
        float aD1 = texture(maskSrc, qt_TexCoord0 + vec2(0.0, r1 * dUV.y)).a;
        float aU1 = texture(maskSrc, qt_TexCoord0 - vec2(0.0, r1 * dUV.y)).a;

        float aR2 = texture(maskSrc, qt_TexCoord0 + vec2(r2 * dUV.x, 0.0)).a;
        float aL2 = texture(maskSrc, qt_TexCoord0 - vec2(r2 * dUV.x, 0.0)).a;
        float aD2 = texture(maskSrc, qt_TexCoord0 + vec2(0.0, r2 * dUV.y)).a;
        float aU2 = texture(maskSrc, qt_TexCoord0 - vec2(0.0, r2 * dUV.y)).a;

        vec2 grad = vec2(
            (aLeft - aRight) * 0.5 + (aL1 - aR1) * 0.32 + (aL2 - aR2) * 0.18,
            (aUp - aDown) * 0.5 + (aU1 - aD1) * 0.32 + (aU2 - aD2) * 0.18
        );

        gradLen = length(grad);
        g = (gradLen > 1e-4) ? (grad / gradLen) : vec2(0.0, -1.0);

        float avgSurround = (aRight + aLeft + aDown + aUp + aR1 + aL1 + aD1 + aU1 + aR2 + aL2 + aD2 + aU2) / 12.0;
        om = clamp(1.0 - avgSurround, 0.0, 1.0);
        t = (1.0 - om) * B;
    }

    vec3 n;
    if (shapeMode < 0.5) {
        n = normalize(vec3(g * 3.0 * om * om * om, 1.0));
    } else {
        // Perfil convexo/cilíndrico para glifos y formas vectoriales:
        // En los bordes gradLen es alto -> refracción pronunciada tipo lente
        // En el interior om da una curvatura natural que no colapsa a plano
        float tilt = clamp(gradLen * 2.4 + om * 1.6, 0.2, 2.5);
        n = normalize(vec3(g * tilt, 1.0));
    }
    vec3 r = refract(vec3(0.0, 0.0, -1.0), n, 1.0 / ior);
    vec2 disp = r.xy / max(-r.z, 0.2) * thickness;

    // LOD adaptativo suave: a bajo frost preserva resolución nativa completa
    float lod = (frost > 0.05) ? clamp(log2(max(frost * 0.65, 1.0)), 0.0, 3.5) : 0.0;
    vec3 col = blurAt(p + disp, lod);

    // Dispersión cromática con desenfoque suave en los canales desplazados
    if (dot(disp, disp) > 0.25 && dispersion > 0.001) {
        col.r = blurAt(p + disp * (1.0 + dispersion), lod).r;
        col.b = blurAt(p + disp * (1.0 - dispersion), lod).b;
    }

    float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
    col = mix(vec3(l), col, saturation);
    col = mix(col, tintColor.rgb, tintAmount);

    // Brillo de borde según dirección de luz orientada en pantalla
    vec2 g_screen = rotateVec(g, rotationRad);
    float facing = max(dot(g_screen, normalize(lightDir)), 0.0);
    float edge;
    if (shapeMode < 0.5) {
        edge = exp(-t / 1.2) * (0.2 + 0.8 * facing) + exp(-t / 5.0) * 0.08;
    } else {
        float strokeEdge = clamp(gradLen * 1.5 + pow(om, 1.3) * 0.85, 0.0, 1.0);
        edge = strokeEdge * (0.35 + 0.65 * facing) * 1.25;
    }
    col += edge * rim;

    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0) * cov * qt_Opacity;
}
