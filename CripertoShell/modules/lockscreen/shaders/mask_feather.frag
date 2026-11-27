#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float featherPx; // 0 = contorno original, >0 = expansión y difuminado gradual hacia afuera
    float mode;      // 0.0 = stencil blanco alpha, 1.0 = cutout RGB de wallpaperSrc + alpha expandido
};

layout(binding = 1) uniform sampler2D maskSrc;
layout(binding = 2) uniform sampler2D wallpaperSrc;

float evalFeatheredAlpha(vec2 uv) {
    float a0 = clamp(textureLod(maskSrc, uv, 0.0).a, 0.0, 1.0);
    if (featherPx <= 0.5) {
        return a0;
    }
    if (a0 >= 0.99) {
        return 1.0;
    }

    vec2 pxStep = 1.0 / max(itemSize, vec2(1.0));
    if (a0 <= 0.002 && featherPx > 4.0) {
        // Rechazo rápido por mipmap en fondo vacío antes de iterar los 56 taps
        float coarseLod = clamp(log2(max(featherPx * 0.30, 1.0)), 1.0, 2.5);
        vec2 fOff = featherPx * pxStep;
        float coarseMax = textureLod(maskSrc, uv, coarseLod).a;
        vec2 cOffs[8] = vec2[8](
            vec2(0.60, 0.0), vec2(-0.60, 0.0), vec2(0.0, 0.60), vec2(0.0, -0.60),
            vec2(0.70, 0.70), vec2(-0.70, 0.70), vec2(0.70, -0.70), vec2(-0.70, -0.70)
        );
        for (int ci = 0; ci < 8; ++ci) {
            coarseMax = max(coarseMax, textureLod(maskSrc, clamp(uv + cOffs[ci] * fOff, vec2(0.0), vec2(1.0)), coarseLod).a);
        }
        if (coarseMax <= 0.0005) {
            return 0.0;
        }
    }

    float maxAlpha = a0;

    // Interleaved Gradient Noise por píxel para eliminar anillos discretos
    float jit = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
    float lod = clamp(log2(max(featherPx * 0.18, 1.0)), 0.0, 2.5);

    const int RINGS = 7;
    const int DIRS = 8;
    for (int ri = 1; ri <= RINGS; ++ri) {
        float rNorm = clamp((float(ri) - 0.5 + jit * 0.85) / float(RINGS), 0.02, 1.0);
        float rPx = rNorm * featherPx;
        float falloff = 1.0 - smoothstep(0.0, 1.0, rNorm);
        float angOffset = float(ri) * 0.39269908; // pi/8 por anillo

        for (int di = 0; di < DIRS; ++di) {
            float ang = float(di) * 0.78539816 + angOffset;
            vec2 off = vec2(cos(ang), sin(ang)) * rPx * pxStep;
            float sA = clamp(textureLod(maskSrc, clamp(uv + off, vec2(0.0), vec2(1.0)), lod).a, 0.0, 1.0);
            maxAlpha = max(maxAlpha, sA * falloff);
        }
    }
    return clamp(maxAlpha, 0.0, 1.0);
}

void main() {
    float outAlpha = evalFeatheredAlpha(qt_TexCoord0);
    if (mode > 0.5) {
        vec3 wpRgb = texture(wallpaperSrc, qt_TexCoord0).rgb;
        fragColor = vec4(wpRgb, 1.0) * outAlpha * qt_Opacity;
    } else {
        fragColor = vec4(1.0) * outAlpha * qt_Opacity;
    }
}
