#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float gradType;       // 0 = linear, 1 = radial, 2 = angular, 3 = diamond
    float stopCount;      // 2..8
    float useSourceAlpha; // 1.0 = multiplicar por texture(source).a, 0.0 = 1.0
    vec2 itemSize;
    vec2 p0;
    vec2 p1;
    vec2 p2;
    vec4 pos03;           // stops 0..3
    vec4 pos47;           // stops 4..7
    vec4 c0; vec4 c1; vec4 c2; vec4 c3;
    vec4 c4; vec4 c5; vec4 c6; vec4 c7;
};

layout(binding = 1) uniform sampler2D source;

float evalGradT(vec2 uv) {
    vec2 d1 = p1 - p0;
    vec2 d2 = p2 - p0;
    float det = d1.x * d2.y - d2.x * d1.y;
    vec2 rel = uv - p0;
    vec2 localUV;
    if (abs(det) < 1e-6) {
        float denom = max(dot(d1, d1), 1e-6);
        localUV = vec2(dot(rel, d1) / denom, 0.0);
    } else {
        float invDet = 1.0 / det;
        localUV = vec2(
            (d2.y * rel.x - d2.x * rel.y) * invDet,
            (-d1.y * rel.x + d1.x * rel.y) * invDet
        );
    }

    if (gradType < 0.5) {
        return clamp(localUV.x, 0.0, 1.0);
    } else if (gradType < 1.5) {
        return clamp(length(localUV), 0.0, 1.0);
    } else if (gradType < 2.5) {
        if (length(localUV) < 1e-6) return 0.0;
        float ang = atan(localUV.y, localUV.x);
        return fract(ang / 6.28318530718);
    }
    return clamp(abs(localUV.x) + abs(localUV.y), 0.0, 1.0);
}

vec4 toPremul(vec4 c) {
    return vec4(c.rgb * c.a, c.a);
}

vec4 evalStopsPremul(float t) {
    float pArr[8];
    pArr[0] = pos03.x; pArr[1] = pos03.y; pArr[2] = pos03.z; pArr[3] = pos03.w;
    pArr[4] = pos47.x; pArr[5] = pos47.y; pArr[6] = pos47.z; pArr[7] = pos47.w;

    vec4 cArr[8];
    cArr[0] = toPremul(c0); cArr[1] = toPremul(c1); cArr[2] = toPremul(c2); cArr[3] = toPremul(c3);
    cArr[4] = toPremul(c4); cArr[5] = toPremul(c5); cArr[6] = toPremul(c6); cArr[7] = toPremul(c7);

    int count = clamp(int(stopCount + 0.5), 2, 8);
    vec4 res = cArr[0];
    for (int i = 0; i < 7; ++i) {
        if (i >= count - 1) break;
        float pa = pArr[i];
        float pb = pArr[i + 1];
        if (t >= pa) {
            float span = pb - pa;
            float f = (span <= 1e-6) ? 1.0 : clamp((t - pa) / span, 0.0, 1.0);
            res = mix(cArr[i], cArr[i + 1], f);
        }
    }
    return clamp(res, 0.0, 1.0);
}

void main() {
    float srcA = (useSourceAlpha > 0.5) ? texture(source, qt_TexCoord0).a : 1.0;
    if (srcA <= 0.0005) {
        fragColor = vec4(0.0);
        return;
    }
    float t = evalGradT(qt_TexCoord0);
    vec4 colPremul = evalStopsPremul(t);
    fragColor = colPremul * srcA * qt_Opacity;
}
