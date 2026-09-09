#version 300 es

// The directive above is deliberately the first line - see night-light.frag
// for why GLES 3.00 is not optional here.
//
// Night light, fading out: warm -> neutral over FADE_SECONDS.
//
// `time` is seconds since Hyprland loaded this shader, measured: it starts at
// 0 on load and runs in real seconds (verified by ramping a channel over 2s and
// sampling the output four times). That is the whole reason the fade can live
// in the shader instead of being stepped from QML - there is no way to push a
// custom uniform into a screen shader.
//
// A shader that reads `time` MUST run with debug:damage_tracking at 0, which
// is what CompositorConfig's hold window is for. With damage tracking on,
// regions that stop being damaged freeze at whatever `time` was when they were
// last drawn - measured as a top strip stuck at t~0, i.e. solid black.
// NightLightService swaps this out for the static night-light.frag (or clears
// it) once the fade is done, so no time-varying shader is ever left loaded
// after damage tracking comes back on.
//
// FADE_SECONDS is mirrored in NightLightService.fadeMs and the tint vector in
// its tintRed/Green/Blue and in night-light.frag. Four copies, all of which
// have to move together.

precision highp float;

in vec2 v_texcoord;
uniform sampler2D tex;
uniform float time;

layout(location = 0) out vec4 fragColor;

const float FADE_SECONDS = 0.6;
const vec3 TINT = vec3(1.0, 0.82, 0.58);

void main() {
    vec4 pixColor = texture(tex, v_texcoord);
    pixColor.rgb *= mix(TINT, vec3(1.0), smoothstep(0.0, FADE_SECONDS, time));
    fragColor = pixColor;
}
