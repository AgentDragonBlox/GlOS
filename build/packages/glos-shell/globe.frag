#version 440
// The globe of the installer: a ball of glass with the land on it. The far side shows faintly through the sea.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float size;      // of the item, in units. The ball leaves a rim of 10 for its shadow
    vec2 look;       // the place in the middle: longitude and latitude, in radians
    float zoom;
    float picked;    // the numbers of the country that is chosen, and of the one under the pointer. 0 for none
    float under;
    float night;
};
layout(binding = 1) uniform sampler2D land;
layout(binding = 2) uniform sampler2D ids;

const float PI = 3.14159265;

vec2 place(vec3 p) { // from a point on the ball, seen from the front, to the map
    float c = cos(look.y), s = sin(look.y);
    vec3 q = vec3(p.x, p.y * c + p.z * s, p.z * c - p.y * s);
    return vec2(fract((look.x + atan(q.x, q.z)) / (2.0 * PI) + 0.5), 0.5 - asin(clamp(q.y, -1.0, 1.0)) / PI);
}
float same(float a, float b) { return b > 0.5 && abs(a - b) < 0.5 ? 1.0 : 0.0; }

void main() {
    float r = size * 0.5 - 10.0;
    vec2 at = (qt_TexCoord0 * size - size * 0.5) / r;
    at.y = -at.y;
    float px = fwidth(at.x);                       // one screen dot
    float d = length(at);

    // Four samples a dot keep coasts and borders smooth.
    float ground = 0.0, line = 0.0, chosen = 0.0, near = 0.0, back = 0.0;
    for (int i = 0; i < 4; i++) {
        vec2 a = (at + px * vec2(i < 2 ? -0.25 : 0.25, (i & 1) == 0 ? -0.25 : 0.25)) / zoom;
        float z = sqrt(max(1.0 - dot(a, a), 0.0));
        vec2 m = place(vec3(a, z));
        vec2 t = texture(land, m).rg;
        float id = floor(texture(ids, m).r * 255.0 + 0.5);
        ground += t.r * 0.25; line += t.g * 0.25;
        chosen += same(id, picked) * 0.25; near += same(id, under) * 0.25;
        back += texture(land, place(vec3(a, -z))).r * 0.25;
    }

    float high = clamp(at.y * 0.5 + 0.5, 0.0, 1.0);
    float edge = smoothstep(0.55, 1.0, d);
    vec3 sea = mix(mix(vec3(0.16, 0.60, 0.90), vec3(0.62, 0.88, 0.99), high), mix(vec3(0.05, 0.10, 0.16), vec3(0.16, 0.26, 0.36), high), night);
    float glass = mix(0.42, 0.74, edge);           // clearer in the middle, fuller where the glass is thicker
    sea = mix(sea, mix(vec3(0.32, 0.62, 0.42), vec3(0.24, 0.42, 0.32), night), back * 0.30 * (1.0 - edge));

    vec3 grass = mix(mix(vec3(0.34, 0.66, 0.16), vec3(0.66, 0.88, 0.36), high), mix(vec3(0.20, 0.40, 0.14), vec3(0.38, 0.62, 0.26), high), night);
    grass = mix(grass, vec3(1.0), near * 0.34);
    vec3 blue = mix(vec3(0.04, 0.38, 0.80), vec3(0.20, 0.64, 0.98), high);
    grass = mix(grass, blue, chosen);
    grass = mix(grass, vec3(1.0), line * mix(mix(0.50, 0.36, night), 0.95, chosen));

    float solid = max(ground, line * 0.7);
    vec4 c = vec4(mix(sea, grass, solid), mix(glass, 0.97, solid));
    c.rgb *= 1.0 - 0.30 * edge * edge;             // rounder towards the edge
    c.rgb = mix(c.rgb, vec3(1.0), 0.55 * smoothstep(0.93, 1.0, d) * (0.35 + 0.65 * high)); // the lit rim

    // One soft light from above, as on the other glass of GlOS.
    vec2 g = (at - vec2(0.0, 0.50)) / vec2(0.74, 0.44);
    float gloss = (1.0 - smoothstep(0.86, 1.0, length(g))) * mix(0.03, 0.40, clamp((at.y - 0.06) / 0.88, 0.0, 1.0)) * mix(1.0, 0.45, night);
    c = vec4(mix(c.rgb, vec3(1.0), gloss), c.a + (1.0 - c.a) * gloss);

    float ball = clamp((1.0 - d) / px + 0.5, 0.0, 1.0);
    float s = length(at - vec2(0.0, -0.035));
    float shade = 0.26 * (1.0 - smoothstep(0.93, 1.0 + 9.0 / r, s)) * (1.0 - ball);
    fragColor = (vec4(c.rgb * c.a, c.a) * ball + vec4(vec3(0.0, 0.09, 0.27) * shade, shade)) * qt_Opacity;
}
