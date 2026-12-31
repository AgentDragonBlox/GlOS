#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 full;       // the whole item
    vec4 box;        // the slab in it: x, y, width, height
    float radius;
    vec4 c0;         // colours from top to bottom: c0 to c1 on the upper half, c2 to c3 on the lower
    vec4 c1;
    vec4 c2;
    vec4 c3;
    vec3 lit;        // light along the top edge: how far down, how soft, how strong
    vec2 ring;       // light all around: how wide, how strong
    vec4 low;        // light along the bottom edge: how far up, how soft, how much smaller, how strong
    vec3 dent;       // a dark inner edge, for things pressed in: how far down, how soft, how strong
    vec3 drop;       // the shadow under it: how far down, how soft, how strong
    float lip;       // a thin light just under it
    vec4 spot;       // a soft patch of light: x, y, half its width, half its height
    vec4 spotHue;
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
    float y = clamp(p.y / s.y, 0.0, 1.0);

    vec4 body = mix(mix(c0, c1, min(y * 2.0, 1.0)), mix(c2, c3, clamp(y * 2.0 - 1.0, 0.0, 1.0)), smoothstep(0.5, 0.51, y));
    if (spotHue.a > 0.0)
        body = over(spotHue * max(1.0 - length((p - spot.xy) / spot.zw), 0.0), body);
    if (dent.z > 0.0)
        body = over(paint(vec3(0.0, 0.094, 0.23), inset(p, s, radius, vec2(0.0, dent.x), dent.y, 0.0) * dent.z), body);
    float dark = (1.0 - inset(p, s, radius, vec2(0.0, lit.x), lit.y, 0.0) * lit.z)
               * (1.0 - inset(p, s, radius, vec2(0.0), 0.0, ring.x) * ring.y)
               * (1.0 - inset(p, s, radius, vec2(0.0, -low.x), low.y, -low.z) * low.w);
    vec4 slab = over(paint(vec3(1.0), 1.0 - dark), body) * cut;

    float shade = drop.z > 0.0 ? inside(p - vec2(0.0, drop.x), s, radius, drop.y) * drop.z : 0.0;
    float under = lip > 0.0 ? inside(p - vec2(0.0, 1.0), s, radius, 0.0) * lip : 0.0;
    fragColor = (slab + over(paint(vec3(1.0), under), paint(vec3(0.0, 0.1, 0.29), shade)) * (1.0 - cut)) * qt_Opacity;
}
