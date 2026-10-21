#include "../Camera.hpp"

#include <cassert>
#include <cstdio>

using namespace QSCamera;

bool near(double a, double b) { return std::abs(a - b) < 1e-9; }

int main() {
    constexpr double width = 1920.0, height = 1080.0, gap = 66.0;
    for (int id = 1; id <= 10; ++id) {
        const auto landing = aligned(id, width, gap);
        assert(near(landing.tx + (id - 1) * (width + gap), 0.0));
        assert(landing.scale == 1.0 && landing.ty == 0.0);
        for (int other = 1; other <= 10; ++other)
            assert(visible(other, width, height, gap, landing) == (other == id));
        const auto zoom = overview(id, width, height, gap, 0.36);
        assert(near(zoom.tx + ((id - 1) * (width + gap) + width / 2.0) * zoom.scale, width / 2.0));
        assert(near(zoom.ty + height / 2.0 * zoom.scale, height / 2.0));
        assert(visible(id, width, height, gap, zoom));
    }
    assert(near(ease(0.25), 0.0625));
    assert(near(ease(0.5), 0.5));
    assert(near(ease(0.75), 0.9375));
    assert(ease(-1.0) == 0.0 && ease(2.0) == 1.0);
    for (double p : {0.0, 0.0625, 0.5, 0.9375, 1.0}) {
        const auto slide = slideGeometry(p, width, height);
        const auto d = slide.desktop;
        assert(near(d.tx + width * d.scale / 2, width / 2));
        assert(near(d.ty + height * d.scale / 2, p * height + height / 2));
        assert(near(slide.curtainY + height, p * height));
        assert(d.ty >= slide.curtainY + height);
        assert(d.scale >= 0.96 && d.scale <= 1.0);
    }
    const auto start = slideGeometry(-1, width, height);
    const auto end = slideGeometry(2, width, height);
    assert(start.desktop.scale == 1 && start.desktop.tx == 0 && start.desktop.ty == 0 && start.curtainY == -height);
    assert(end.desktop.scale == 0.96 && end.desktop.ty >= height && end.curtainY == 0);
    assert(slideGeometry(NAN, width, height).curtainY == 0);
    Animation animation;
    animation.current = aligned(2, width, gap);
    animation.retarget(overview(2, width, height, gap, 0.36), 210, 1000.0);
    assert(!animation.sample(1052.5));
    const auto intermediate = animation.current;
    // Landing during opening starts at the sampled camera, without a jump.
    animation.retarget(aligned(4, width, gap), 300, 1052.5);
    assert(near(animation.current.scale, intermediate.scale));
    assert(near(animation.current.tx, intermediate.tx));
    assert(!animation.sample(1202.5));
    assert(near(animation.current.tx, (intermediate.tx + aligned(4, width, gap).tx) / 2.0));
    assert(animation.sample(1352.5));
    assert(!animation.running && animation.current.tx == aligned(4, width, gap).tx);
    assert(!animation.sample(1500.0));
    animation.retarget(overview(10, width, height, gap, 0.36), 0, 1500.0);
    assert(!animation.running && animation.current.scale == 0.36);
    // Boundary contact alone does not count as screen intersection.
    assert(!visible(1, width, height, gap, {1.0, -width, 0.0}));
    assert(!visible(1, width, height, gap, {1.0, width, 0.0}));
    assert(visible(1, width, height, gap, {1.0, -width + 0.25, 0.0}));
    assert(!visible(1, width, height, gap, {1.0, 0.0, height}));
    // A close/reopen discards the previous animation and aligns the new origin.
    animation = {};
    animation.current = aligned(7, width, gap);
    animation.retarget(overview(7, width, height, gap, 0.36), 200, 2000.0);
    assert(animation.current.scale == 1.0 && animation.current.tx == aligned(7, width, gap).tx);
    std::puts("PASS: alignment, centering, culling, easing, retargeting, instant "
              "calls, reopen, slide geometry");
}
