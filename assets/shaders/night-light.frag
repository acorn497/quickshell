#version 300 es

// The directive above is deliberately the first line. GLES 3.00, matching
// Hyprland 0.56's own shaders exactly - this file is passthru.frag from
// /usr/include/hyprland/src/render/shaders/ with one line added. It gets
// linked against tex300.vert / tex320.vert, and a program whose stages
// disagree on the language version does not link at all: the old
// `varying` / `texture2D` / `gl_FragColor` form carries no #version, so it
// defaults to 100 and Hyprland reports "Screen shader parser: Error linking
// program: all shaders must use the same shading language version".
//
// Night light proper: applied to the whole composited output, so this is the
// only pass that can warm every surface including other clients' windows.
//
// A flat per-channel multiply rather than a blackbody conversion: the input
// is already sRGB-encoded and gamma-corrected, so a physically derived
// temperature curve would have to be un-gamma'd to mean anything, and at one
// fixed warmth the difference is not visible. These are roughly 4000K.
//
// Green is held near full and only blue is pulled hard, which keeps text
// contrast intact - dropping green with it is what makes cheap night modes
// look muddy rather than warm.

precision highp float;

in vec2 v_texcoord; // is in 0-1
uniform sampler2D tex;

layout(location = 0) out vec4 fragColor;

// These three are mirrored in NightLightService's tintRed/Green/Blue, which
// is what colours the quick-action tile. Change one, change the other.
void main() {
    vec4 pixColor = texture(tex, v_texcoord);
    pixColor.rgb *= vec3(1.0, 0.82, 0.58);
    fragColor = pixColor;
}
