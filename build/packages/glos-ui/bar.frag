#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 full;       // the whole item
    vec4 box;        // the bar in it: x, y, width, height
    float radius;
    float night;
    vec4 tint;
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
    float day = 1.0 - night;
    float cut = inside(p, s, radius, 0.0);

    // Lit edges, top and bottom, over the tint.
    float dark = (1.0 - inset(p, s, radius, vec2(0.0, 1.2), 0.8, 0.0) * mix(0.70, 0.95, day))
               * (1.0 - inset(p, s, radius, vec2(0.0, -1.0), 0.8, 0.0) * mix(0.40, 0.70, day))
               * (1.0 - inset(p, s, radius, vec2(0.0), 0.0, 1.0) * mix(0.16, 0.26, day))
               * (1.0 - inset(p, s, radius, vec2(0.0, 7.0), 9.0, -8.0) * mix(0.35, 0.60, day))
               * (1.0 - inset(p, s, radius, vec2(0.0, -7.0), 9.0, -8.0) * mix(0.25, 0.45, day));
    vec4 bar = over(paint(vec3(1.0), 1.0 - dark), paint(tint.rgb, tint.a)) * cut;

    float shade = inside(p - vec2(0.0, 8.0), s, radius, 22.0) * 0.26 * (1.0 - cut);
    fragColor = (bar + paint(vec3(0.0, 0.094, 0.275), shade)) * qt_Opacity;
}
