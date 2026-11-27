#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float inverted; // 0.0 = clipping (conservar donde mask.a == 1), 1.0 = cutout (borrar donde mask.a == 1)
};

layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D maskSource;

void main() {
    vec4 src = texture(source, qt_TexCoord0);
    float m = clamp(texture(maskSource, qt_TexCoord0).a, 0.0, 1.0);
    float factor = (inverted > 0.5) ? (1.0 - m) : m;
    fragColor = src * factor * qt_Opacity;
}
