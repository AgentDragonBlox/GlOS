#version 440
// The time in figures of thick clear glass, over a still picture. digits.png tells how far each point is from the edge
// of a figure. One figure flows into the next because the ways between two such distances are shapes as well.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 full;       // the drawing, with room for the shadow
    vec2 free;       // that room
    vec2 at;         // where the figures lie on the picture
    vec2 room;       // size of the picture
    float zoom;      // how much larger they are shown
    vec4 was;        // the figures before
    vec4 now;        // and after
    vec4 turn;       // how far each has come
    vec3 grade;      // colour, light, bend
    vec4 tint;
    vec4 light;      // lit edge, light gathered at the far side, ring, glint
    vec4 shade;
};
layout(binding = 1) uniform sampler2D src;
layout(binding = 2) uniform sampler2D shapes;

const float HIGH = 88.0, RIM = 11.0;

float figure(vec2 q, float n) { // in figure heights from its middle
    vec2 c = q * 128.0, k = clamp(c, vec2(-79.0, -87.0), vec2(79.0, 87.0));
    vec2 t = texture(shapes, (k + vec2(80.0 + n * 160.0, 88.0)) / vec2(1760.0, 176.0)).rg;
    return (t.g * 24.0 - t.r * 18.0 + length(c - k)) / 128.0;
}
float one(vec2 p, float x, float a, float b, float t) {
    vec2 q = (p - vec2(x, 55.0)) / HIGH;
    if (abs(q.x) > 0.62) return 1.0;
    // On the way it swells a little, as a drop would.
    return t <= 0.0 ? figure(q, a) : t >= 1.0 ? figure(q, b) : mix(figure(q, a), figure(q, b), t) - 0.045 * sin(3.14159 * t);
}
float edge(vec2 p) {
    float d = min(one(p, 40.0, was.x, now.x, turn.x), one(p, 110.0, was.y, now.y, turn.y));
    d = min(d, min(one(p, 214.0, was.z, now.z, turn.z), one(p, 284.0, was.w, now.w, turn.w)));
    return min(d, one(p, 162.0, 10.0, 10.0, 0.0)) * HIGH;
}
vec3 look(vec2 p) {
    vec3 sum = vec3(0.0);
    for (int j = 0; j < 2; j++) for (int i = 0; i < 2; i++)
        sum += texture(src, clamp((at + (p + (vec2(i, j) - 0.5) * 1.4) * zoom) / room, vec2(0.001), vec2(0.999))).rgb;
    return sum * 0.25;
}

void main() {
    vec2 p = qt_TexCoord0 * full - free;
    float dots = 1.0 / max(fwidth(p.y), 1e-4), d = edge(p), depth = -d;
    float cut = clamp(0.5 - d * dots, 0.0, 1.0);
    float under = edge(p - vec2(0.0, 4.5));
    float dark = shade.a * (1.0 - smoothstep(-5.0, 15.0, under)) + shade.a * 0.5 * (1.0 - smoothstep(0.0, 2.2, d));
    vec4 below = vec4(shade.rgb / max(shade.a, 0.01), 1.0) * min(dark, 1.0);
    if (cut <= 0.0) { fragColor = below * qt_Opacity; return; }

    const float e = 1.3;
    vec2 n = vec2(edge(p + vec2(e, 0.0)) - edge(p - vec2(e, 0.0)), edge(p + vec2(0.0, e)) - edge(p - vec2(0.0, e))) / (2.0 * e);
    float steep = length(n);
    n /= max(steep, 1e-3);
    // Round like a rod of glass: flat along its spine, steep at the edge.
    float m = pow(clamp(1.0 - depth / RIM, 0.0, 1.0), 1.5) * min(steep, 1.0);
    vec2 move = n * m * grade.z;
    vec3 c = vec3(look(p + move).r, look(p + move * 0.955).g, look(p + move * 0.91).b);
    c = mix(vec3(dot(c, vec3(0.213, 0.715, 0.072))), c, grade.x) * grade.y;
    c = c * (1.0 - tint.a) + tint.rgb; // Qt has already multiplied it

    float up = dot(n, vec2(-0.42, -0.907));
    float near = exp(-pow((depth - 1.1) / 1.0, 2.0)), inner = exp(-pow((depth - 5.0) / 2.6, 2.0));
    float shine = light.x * smoothstep(0.15, 1.0, up) * near + light.x * 0.32 * smoothstep(0.5, 1.0, up) * inner
        + light.y * smoothstep(0.1, 1.0, -up) * (0.75 * near + 0.42 * inner) + light.z * exp(-depth * depth / 1.6);
    // While a figure changes, a glint runs through it.
    float x = p.x, t = x < 75.0 ? turn.x : x < 162.0 ? turn.y : x < 249.0 ? turn.z : turn.w, c0 = x < 75.0 ? 40.0 : x < 162.0 ? 110.0 : x < 249.0 ? 214.0 : 284.0;
    if (t > 0.0 && t < 1.0) shine += light.w * sin(3.14159 * t) * exp(-pow(((p.x - c0) * 0.8 + (p.y - 55.0) * 0.5 - (t * 2.0 - 1.0) * 70.0) / 13.0, 2.0));
    c = mix(c, vec3(1.0), clamp(shine, 0.0, 1.0));
    fragColor = mix(below, vec4(clamp(c, 0.0, 1.0), 1.0), cut) * qt_Opacity;
}
