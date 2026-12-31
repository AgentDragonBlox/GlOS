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

// One soft slanted reflection: full at 'a', almost gone at 'b'. All in parts of the slant's length.
float streak(float t, float a, float b, float bright, float faint, float edge) {
    return smoothstep(a, a + 0.004, t) * (1.0 - smoothstep(b, b + 0.004, t)) * mix(bright, faint, clamp((t - a) / (b - a), 0.0, 1.0));
}

void main() {
    dots = 1.0 / max(fwidth(qt_TexCoord0.y * full.y), 1e-4);
    vec2 p = qt_TexCoord0 * full;
    float day = 1.0 - dim;

    // 112 degrees, measured the way CSS does.
    vec2 way = vec2(0.92718, 0.37461);
    float t = dot(p - full * 0.5, way) / (full.x * way.x + full.y * way.y) + 0.5;
    float shine = streak(t, 0.08, 0.19, mix(0.10, 0.26, day), 0.04, 0.0)
                + streak(t, 0.24, 0.30, mix(0.07, 0.20, day), 0.02, 0.0)
                + streak(t, 0.68, 0.82, mix(0.08, 0.22, day), 0.03, 0.0);
    float glow = 0.4 * max(1.0 - length(p - pointer) / 300.0, 0.0);

    float dark = (1.0 - inset(p, full, radius, vec2(0.0, 1.5), 1.0, 0.0) * mix(0.60, 0.95, day))
               * (1.0 - inset(p, full, radius, vec2(0.0), 0.0, 1.0) * mix(0.22, 0.42, day))
               * (1.0 - inset(p, full, radius, vec2(0.0, -12.0), 18.0, -12.0) * mix(0.30, 0.70, day));
    float light = 1.0 - dark * (1.0 - glow) * (1.0 - shine);
    fragColor = over(paint(vec3(1.0), light), paint(tint.rgb, tint.a)) * inside(p, full, radius, 0.0)
              * (hole.z > 0.0 ? 1.0 - inside(p - hole.xy, hole.zw, holeRadius, 0.0) : 1.0) * qt_Opacity;
}
