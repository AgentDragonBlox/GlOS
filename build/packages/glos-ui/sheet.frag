#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 full;       // the whole item
    vec4 box;        // the sheet in it: x, y, width, height
    float radius;
    float dim;       // night or black glass: quieter reflections
    float black;
    vec4 upper;      // the tint at the top and at the bottom
    vec4 lower;
    vec3 drop;       // the shadow: how far down, how soft, how strong
    float calm;      // 1: no slanted reflections, where keys lie on it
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
float streak(float t, float a, float b, float bright, float faint) {
    return smoothstep(a, a + 0.004, t) * (1.0 - smoothstep(b, b + 0.004, t)) * mix(bright, faint, clamp((t - a) / (b - a), 0.0, 1.0));
}
// How far along a slanted line p is, 0 to 1, measured the way CSS does.
float along(vec2 p, vec2 s, vec2 way) {
    return dot(p - s * 0.5, way) / (s.x * abs(way.x) + s.y * abs(way.y)) + 0.5;
}
float grain(vec2 p) {
    return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
}

void main() {
    dots = 1.0 / max(fwidth(qt_TexCoord0.y * full.y), 1e-4);
    vec2 p = qt_TexCoord0 * full - box.xy;
    vec2 s = box.zw;
    float day = 1.0 - dim;
    float cut = inside(p, s, radius, 0.0);

    float t = along(p, s, vec2(0.92718, 0.37461));
    float shine = streak(t, 0.08, 0.19, mix(0.10, 0.26, day), 0.04)
                + streak(t, 0.24, 0.30, mix(0.07, 0.20, day), 0.02)
                + streak(t, 0.68, 0.82, mix(0.08, 0.22, day), 0.03);
    shine *= 1.0 - calm;
    vec4 body = over(paint(vec3(1.0), shine), black > 0.5 ? vec4(0.0) : mix(upper, lower, clamp(p.y / s.y, 0.0, 1.0)));
    float speck = grain(p * dots) * 0.045;
    body = over(speck > 0.0 ? paint(vec3(1.0), speck) : paint(vec3(0.0), -speck), body);
    if (black > 0.5) { // smoke over all of it, with one long reflection
        body = over(mix(upper, lower, clamp(p.y / s.y, 0.0, 1.0)), body);
        float w = along(p, s, vec2(0.20791, 0.97815));
        body = over(paint(vec3(1.0), (1.0 - smoothstep(0.34, 0.344, w)) * mix(0.17, 0.03, clamp(w / 0.34, 0.0, 1.0))), body);
    }
    float dark = (1.0 - inset(p, s, radius, vec2(0.0, 1.2), 0.8, 0.0) * 0.90)
               * (1.0 - inset(p, s, radius, vec2(0.0), 0.0, 1.0) * mix(0.30, 0.34, black))
               * (1.0 - inset(p, s, radius, vec2(0.0), 16.0, 0.0) * mix(0.16, 0.12, black));
    vec4 sheet = over(paint(vec3(1.0), 1.0 - dark), body) * cut;
    float shade = inside(p - vec2(0.0, drop.x), s, radius, drop.y) * drop.z * (1.0 - cut);
    fragColor = (sheet + paint(vec3(0.0, 0.094, 0.275), shade)) * qt_Opacity;
}
