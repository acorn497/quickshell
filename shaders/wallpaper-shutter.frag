#version 440

// Lens iris for WallpaperShutter. Every blade's inner edge is a gently curved line at distance
// `apothem` from the centre; a pixel belongs to the blades whose edge it lies beyond. Of those
// (always a contiguous run around the circle) the most counter-clockwise one is on top, so every
// edge stays visible from its aperture corner outwards and the blades form one seamless pinwheel
// with no blade cut off where the stacking order wraps around.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;          // item size in px
    float apothem;      // edge distance from the centre in px; 0 = closed
    float sweep;        // aperture rotation in radians
    float closedness;   // 0 open .. 1 closed
    float bladeCount;
};

const int MAX_BLADES = 12;
const float PI = 3.14159265;
// Blade edges bow so the aperture reads round rather than polygonal.
const float CURVE = 0.32;
// Light comes from the upper left.
const vec2 LIGHT = vec2(-0.6, -0.8);

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * size;
    int n = clamp(int(bladeCount + 0.5), 3, MAX_BLADES);
    float stepAngle = 2.0 * PI / float(n);
    float soft = apothem * 0.8 + 30.0;

    float e[MAX_BLADES];      // how far the pixel lies beyond each blade's edge, ~px
    float facing[MAX_BLADES]; // how much each blade's edge faces the light
    float nearest = 1e6;
    for (int i = 0; i < n; i++) {
        float a = float(i) * stepAngle + sweep;
        vec2 nrm = vec2(cos(a), sin(a));
        float t = dot(p, vec2(-nrm.y, nrm.x));
        float edge = apothem - CURVE * (sqrt(soft * soft + t * t) - soft);
        e[i] = dot(p, nrm) - edge;
        facing[i] = dot(-nrm, LIGHT);
        nearest = min(nearest, -e[i]);
    }

    // Light falling through the aperture dims as it narrows and in the blades' shade near the rim.
    float rimShade = 0.55 * exp(-max(nearest, 0.0) / 22.0);
    float alpha = clamp(closedness * 0.28 + rimShade * (1.0 - closedness * 0.28), 0.0, 1.0);
    vec3 col = vec3(0.0);

    // Top blade: covered (within the 1 px antialias band) while its counter-clockwise neighbour is not.
    int top = -1;
    for (int i = 0; i < n; i++) {
        int j = i + 1 < n ? i + 1 : 0;
        if (e[i] > -1.0 && e[j] <= -1.0)
            top = i;
    }
    if (top < 0 && e[0] > -1.0)
        top = 0;   // the closed centre, where every blade overlaps

    if (top >= 0) {
        float grain = hash(floor(p * 0.5)) - 0.5;
        // Bottom of the stack first, ending with the top blade.
        for (int m = 1; m <= n; m++) {
            int i = top + m >= n ? top + m - n : top + m;
            int above = i + 1 < n ? i + 1 : 0;
            float cover = clamp(e[i] + 0.5, 0.0, 1.0);
            if (cover <= 0.0)
                continue;

            float a = float(i) * stepAngle + sweep;
            // Each blade sits at its own angle to the light, so neighbours read as separate plates.
            float tone = 0.5 + 0.5 * cos(a + PI - atan(LIGHT.y, LIGHT.x));
            vec3 c = mix(vec3(0.050, 0.052, 0.056), vec3(0.098, 0.101, 0.107), tone);
            // A faint sheen along the inner edge; the finish is matte, so it stays low.
            c *= 1.0 + 0.10 * exp(-max(e[i], 0.0) / 90.0);
            c += grain * 0.014;
            // Machined lip: bright on edges turned to the light, a dark line just behind it.
            float lip = 1.0 - smoothstep(0.0, 1.8, e[i]);
            c += vec3(0.13, 0.135, 0.14) * lip * (0.35 + 0.65 * max(facing[i], 0.0));
            c *= 1.0 - 0.30 * smoothstep(1.8, 2.6, e[i]) * (1.0 - smoothstep(2.6, 4.0, e[i]));
            // Shadow of the blade above, cast just past its edge.
            if (e[above] < 0.0)
                c *= 1.0 - 0.6 * exp(e[above] / 14.0);

            col = c * cover + col * (1.0 - cover);
            alpha = cover + alpha * (1.0 - cover);
        }
    }

    fragColor = vec4(col, alpha) * qt_Opacity;
}
