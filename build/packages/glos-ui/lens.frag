#version 440
// Thick clear glass over a still picture: a bend at the rim that pulls in what lies next to it, a light frost, a sheen.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;       // of the glass
    vec2 at;         // where it lies on the picture
    vec2 room;       // size of the picture
    float radius;
    float rim;       // how far in the bend reaches
    float soft;      // how quickly it lets go
    vec4 pull;       // how far each edge reaches out: top, right, bottom, left. Below 0 turns over what is behind the glass
    vec3 grade;      // colour, light, frost
    vec3 sheen;      // light at the top left, at the bottom right, and along the inside of the rim
};
layout(binding = 1) uniform sampler2D src;

vec3 look(vec2 p) {
    vec3 sum = vec3(0.0);
    float all = 0.0;
    for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
        float w = exp(-0.72 * float(i * i + j * j));
        sum += texture(src, clamp((at + p + vec2(i, j) * grade.z * 1.2) / room, vec2(0.001), vec2(0.999))).rgb * w;
        all += w;
    }
    return sum / all;
}
float noise(vec2 p) { return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453); }

void main() {
    vec2 p = qt_TexCoord0 * size, d = p - size * 0.5;
    float dots = 1.0 / max(fwidth(p.y), 1e-4);
    vec2 q = abs(d) - (size * 0.5 - radius), o = max(q, 0.0);
    float len = length(o), depth = radius - len - min(max(q.x, q.y), 0.0);
    vec2 n = len > 0.0 ? o / len : (q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
    float m = pow(clamp(1.0 - depth / rim, 0.0, 1.0), soft);
    vec2 move = vec2(d.x > 0.0 ? pull.y : -pull.w, d.y > 0.0 ? pull.z : -pull.x) * n * m;
    float most = max(max(abs(pull.x), abs(pull.y)), max(abs(pull.z), abs(pull.w)));
    vec3 c = look(p + move);
    if (m > 0.002) c = vec3(c.r, look(p + move * (1.0 - 1.6 / most)).g, look(p + move * (1.0 - 3.2 / most)).b);

    c = mix(vec3(dot(c, vec3(0.213, 0.715, 0.072))), c, grade.x) * grade.y;
    vec2 u = p / size;
    c = mix(c, vec3(1.0), sheen.x * max(1.0 - length((u - vec2(0.22, 0.0)) / vec2(1.2, 0.9)) / 0.62, 0.0));
    c = mix(c, vec3(1.0), sheen.y * max(1.0 - length((u - vec2(0.82, 1.0)) / vec2(0.9, 0.6)) / 0.7, 0.0));
    c = mix(c, vec3(1.0), sheen.z * 0.5 * exp(-depth * depth / 50.0));
    c += (noise(p * dots) - 0.5) * 0.022;
    float cut = clamp(0.5 + depth * dots, 0.0, 1.0);
    fragColor = vec4(clamp(c, 0.0, 1.0) * cut, cut) * qt_Opacity;
}
