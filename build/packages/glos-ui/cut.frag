#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 full;       // the whole item
    vec4 box;        // what is cut out of it: x, y, width, height
    float radius;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 p = qt_TexCoord0 * full;
    float dots = 1.0 / max(fwidth(p.y), 1e-4);
    vec2 q = abs(p - box.xy - box.zw * 0.5) - box.zw * 0.5 + radius;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    fragColor = texture(source, qt_TexCoord0) * clamp(0.5 + d * dots, 0.0, 1.0) * qt_Opacity;
}
