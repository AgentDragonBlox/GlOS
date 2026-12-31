#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 full;       // the bar
    float radius;
    float at;        // where along the bar the glow sits
    vec2 pointer;    // where the pointer is, for the slightly brighter spot
    float wide;
    vec3 tone;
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

// A round fade: 0 in the middle, 1 at its rim.
float reach(vec2 p, vec2 middle, vec2 size) { return length((p - middle) / size); }
// A fade through two colours; the middle one sits at 'stop'.
vec4 fade(float t, vec4 a, float stop, vec4 b) {
    return t < stop ? mix(a, b, t / stop) : mix(b, vec4(0.0), clamp((t - stop) / (1.0 - stop), 0.0, 1.0));
}

void main() {
    dots = 1.0 / max(fwidth(qt_TexCoord0.y * full.y), 1e-4);
    vec2 p = qt_TexCoord0 * full;
    float h = full.y;
    float d = boxDistance(p, full, radius);

    vec4 c = paint(vec3(1.0), 0.13 * max(1.0 - reach(p, pointer, vec2(26.0)), 0.0));
    c = over(c, fade(reach(p, vec2(at, h), vec2(30.0 * wide, 15.0)), paint(vec3(1.0), 0.62), 0.45, paint(tone, 0.42)));
    c = over(c, paint(vec3(1.0), 0.34 * max(1.0 - reach(p, vec2(at, 0.0), vec2(28.0 * wide, 9.0)), 0.0)));
    c = over(c, fade(reach(p, vec2(at, h * 0.5), vec2(40.0 * wide, 54.0)), paint(tone, 0.34), 0.5, paint(tone, 0.25)));
    c = over(c, paint(vec3(1.0), 0.13 * clamp((1.0 - reach(p, vec2(at, h * 0.5), vec2(36.0 * wide, 50.0))) * 2.0, 0.0, 1.0)));

    // The bar's own edge lights up next to it.
    float ring = clamp(0.5 + (d + 1.5) * dots, 0.0, 1.0);
    c = over(fade(reach(p, vec2(at, h * 0.5), vec2(64.0 * wide, 70.0)), vec4(1.0), 0.45, paint(tone, 0.75)) * ring, c);
    fragColor = c * clamp(0.5 - d * dots, 0.0, 1.0) * qt_Opacity;
}
