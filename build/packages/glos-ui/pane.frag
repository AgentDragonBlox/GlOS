#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 full;       // the whole item, with room for the shadow
    vec4 box;
    float radius;
    vec4 tint;
    vec4 edge;       // how bright: line on top, line around, sheen at the top, sheen a third down
    vec3 shade;      // shadow: strength, blur, drop
    vec3 glow;       // the frame's soft light, seen through the frost: x, y, strength
};

float dots;      // screen dots per unit, measured where it is drawn

// How much of a pixel lies inside a rounded box that starts at 0,0; soft is the blur of its edge.
float boxDistance(vec2 p, vec2 size, float r) {
    vec2 q = abs(p - size * 0.5) - size * 0.5 + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
float inside(vec2 p, vec2 size, float r, float soft) {
    float d = boxDistance(p, size, r);
    if (soft <= 0.0) return clamp(0.5 - d * dots, 0.0, 1.0);
    float t = d / (soft * 0.7071);               // the edge of a gaussian blur, sigma = soft / 2
    return 0.5 - 0.5 * sign(t) * sqrt(1.0 - exp(-1.2732 * t * t));
}
// The light a CSS inset shadow leaves: everything outside a moved, shrunk copy of the box.
float inset(vec2 p, vec2 size, float r, vec2 move, float soft, float grow) {
    return 1.0 - inside(p - move - grow, size - 2.0 * grow, max(r - grow, 0.0), soft);
}
vec4 over(vec4 top, vec4 under) { return top + under * (1.0 - top.a); }
vec4 paint(vec3 c, float a) { return vec4(c * a, a); }

void main() {
    dots = 1.0 / max(fwidth(qt_TexCoord0.y * full.y), 1e-4);
    vec2 p = qt_TexCoord0 * full - box.xy;
    vec2 s = box.zw;
    float cut = inside(p, s, radius, 0.0);
    float t = p.y / s.y;
    float sheen = t < 0.34 ? mix(edge.z, edge.w, t / 0.34) : edge.w * clamp((0.60 - t) / 0.26, 0.0, 1.0);
    float dark = (1.0 - inset(p, s, radius, vec2(0.0, 1.0), 0.0, 0.0) * edge.x)
               * (1.0 - inset(p, s, radius, vec2(0.0), 0.0, 1.0) * edge.y)
               * (1.0 - sheen);
    float behind = glow.z * smoothstep(0.0, 1.0, 1.0 - length(p - glow.xy) / 330.0);
    vec4 pane = over(paint(vec3(1.0), 1.0 - dark), over(paint(tint.rgb, tint.a), paint(vec3(1.0), behind))) * cut;
    float dusk = inside(p - vec2(0.0, shade.z), s, radius, shade.y) * shade.x * (1.0 - cut);
    fragColor = (pane + paint(vec3(0.0, 0.118, 0.275), dusk)) * qt_Opacity;
}
