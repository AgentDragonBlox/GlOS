#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 full;
    float radius;
    float dim;       // night or black glass: quieter edges
    vec2 pointer;
    vec4 tint;
    vec4 hole;       // the frosted panel, drawn separately: x, y, width, height
    float holeRadius;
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
    vec2 p = qt_TexCoord0 * full;
    float day = 1.0 - dim;

    float glow = 0.4 * max(1.0 - length(p - pointer) / 300.0, 0.0);

    float dark = (1.0 - inset(p, full, radius, vec2(0.0, 1.5), 1.0, 0.0) * mix(0.60, 0.95, day))
               * (1.0 - inset(p, full, radius, vec2(0.0), 0.0, 1.0) * mix(0.22, 0.42, day))
               * (1.0 - inset(p, full, radius, vec2(0.0, -12.0), 18.0, -12.0) * mix(0.30, 0.70, day));
    float light = 1.0 - dark * (1.0 - glow);
    fragColor = over(paint(vec3(1.0), light), paint(tint.rgb, tint.a)) * inside(p, full, radius, 0.0)
              * (hole.z > 0.0 ? 1.0 - inside(p - hole.xy, hole.zw, holeRadius, 0.0) : 1.0) * qt_Opacity;
}
