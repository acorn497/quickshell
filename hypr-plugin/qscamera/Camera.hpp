#pragma once

#include <algorithm>
#include <cmath>

namespace QSCamera {
struct Transform {
    double scale = 1.0;
    double tx = 0.0;
    double ty = 0.0;
};

inline Transform aligned(int id, double width, double gap) noexcept { return {1.0, -(id - 1) * (width + gap), 0.0}; }

inline Transform overview(int id, double width, double height, double gap, double scale) noexcept {
    return {scale, width * 0.5 - ((id - 1) * (width + gap) + width * 0.5) * scale, height * (1.0 - scale) * 0.5};
}

inline double ease(double progress) noexcept {
    const double t = std::clamp(progress, 0.0, 1.0);
    return t < 0.5 ? 4.0 * t * t * t : 1.0 - std::pow(-2.0 * t + 2.0, 3.0) * 0.5;
}

struct SlideGeometry {
    Transform desktop;
    double curtainY;
};

inline SlideGeometry slideGeometry(double progress, double width, double height) noexcept {
    const double p = std::isfinite(progress) ? std::clamp(progress, 0.0, 1.0) : 1.0;
    const double scale = 0.96 + 0.04 * (1.0 - p);
    return {{scale, width * (1.0 - scale) * 0.5, p * height + height * (1.0 - scale) * 0.5}, (p - 1.0) * height};
}

struct Animation {
    Transform from, target, current;
    double startMs = 0.0;
    int durationMs = 0;
    bool running = false;

    bool sample(double nowMs) noexcept {
        if (!running)
            return false;
        const double progress = std::clamp((nowMs - startMs) / durationMs, 0.0, 1.0);
        const double t = ease(progress);
        current = {from.scale + (target.scale - from.scale) * t, from.tx + (target.tx - from.tx) * t, from.ty + (target.ty - from.ty) * t};
        if (progress < 1.0)
            return false;
        current = target;
        running = false;
        return true;
    }

    void retarget(Transform destination, int duration, double nowMs) noexcept {
        sample(nowMs);
        from = current;
        target = destination;
        startMs = nowMs;
        durationMs = duration;
        running = duration > 0;
        if (!running)
            current = target;
    }
};

inline bool visible(int id, double width, double height, double gap, Transform camera) noexcept {
    const double x = camera.tx + (id - 1) * (width + gap) * camera.scale;
    return x < width && x + width * camera.scale > 0.0 && camera.ty < height && camera.ty + height * camera.scale > 0.0;
}
} // namespace QSCamera
