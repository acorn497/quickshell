#version 440

// Rounded-corner "cover" image for the wallpaper browser cards. Replaces layer + OpacityMask
// (two offscreen buffers per card) with one draw: the image is sampled straight from its
// texture, cropped to fill like Image.PreserveAspectCrop, and faded out at the corners.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;      // item size in px
    float radius;       // corner radius in px
    float imageAspect;  // image width / height; 0 = unknown, stretch
};

layout(binding = 1) uniform sampler2D src;

void main() {
    vec2 uv = qt_TexCoord0;
    float itemAspect = itemSize.x / max(itemSize.y, 1.0);
    if (imageAspect > 0.0) {
        if (imageAspect > itemAspect)
            uv.x = 0.5 + (uv.x - 0.5) * itemAspect / imageAspect;
        else
            uv.y = 0.5 + (uv.y - 0.5) * imageAspect / itemAspect;
    }

    vec2 p = (qt_TexCoord0 - 0.5) * itemSize;
    vec2 q = abs(p) - (itemSize * 0.5 - vec2(radius));
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float cover = clamp(0.5 - d, 0.0, 1.0);

    fragColor = texture(src, uv) * (cover * qt_Opacity);
}
