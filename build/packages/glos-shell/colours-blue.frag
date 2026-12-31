#version 300 es
// For eyes that hardly see blue: what they would miss is moved to colours they do see. See glos_ease_of_use in desktop.lua.
precision mediump float;
in vec2 v_texcoord;
uniform sampler2D tex;
layout(location = 0) out vec4 fragColor;
void main() {
    vec4 c = texture(tex, v_texcoord);
    fragColor = vec4(clamp(mat3(3.6143, 1.6143, 0.0000, -2.6144, -0.6144, 0.0000, -0.0000, -0.0000, 1.0000) * c.rgb, 0.0, 1.0), c.a);
}
