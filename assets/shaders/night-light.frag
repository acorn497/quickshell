// Night light. Hyprland's decoration:screen_shader, applied to the whole
// composited output, so this is the only pass that can warm every surface
// including other clients' windows.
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

varying vec2 v_texcoord;
uniform sampler2D tex;

// These three are mirrored in NightLightService's tintRed/Green/Blue, which
// is what colours the quick-action tile. Change one, change the other.
void main() {
    vec4 pixColor = texture2D(tex, v_texcoord);
    pixColor.rgb *= vec3(1.0, 0.82, 0.58);
    gl_FragColor = pixColor;
}
