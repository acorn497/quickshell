// Framebuffer/pass approach derived from hyprexpo b6e0805; see LICENSE.
#include "Camera.hpp"

#include <array>
#include <charconv>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <string_view>

#include <hyprland/src/config/ConfigManager.hpp>
#include <hyprland/src/config/values/types/ColorValue.hpp>
#include <hyprland/src/config/values/types/FloatValue.hpp>
#include <hyprland/src/config/values/types/IntValue.hpp>
#include <hyprland/src/desktop/Workspace.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/Window.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/managers/EventManager.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/protocols/SessionLock.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/output/MonitorResources.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/pass/PreBlurElement.hpp>
#include <hyprland/src/state/WorkspaceState.hpp>
#include <lua.hpp>

using namespace QSCamera;

namespace {
// Expose base member pointers without changing headers or downcasting the
// renderer.
struct RendererAccess : Render::IHyprRenderer {
    static auto background() { return &RendererAccess::renderBackground; }
    static auto windows() { return &RendererAccess::renderWorkspaceWindows; }
    static auto fullscreen() { return &RendererAccess::renderWorkspaceWindowsFullscreen; }
    static auto layer() { return &RendererAccess::renderLayer; }
    static auto window() { return &RendererAccess::renderWindow; }
    static auto dragIcon() { return &RendererAccess::renderDragIcon; }
    static auto lockSurface() { return &RendererAccess::renderSessionLockSurface; }
    static auto begin() { return &RendererAccess::beginRender; }
};

using RenderWorkspace = void (*)(void *, PHLMONITOR, PHLWORKSPACE, const Time::steady_tp &, const CBox &);
using DamageBox = void (*)(void *, const CBox &);
using DamageRegion = void (*)(void *, const pixman_region32_t *);
using ShouldRender = bool (*)(void *, PHLWINDOW, PHLMONITOR);
using RenderLayer = void (*)(void *, PHLLS, PHLMONITOR, const Time::steady_tp &, bool, bool);

// Strip contract: 10 plates W x H, x=(i-1)*(W+66), y=0; s0=0.36.
// Authored size=(10*W+9*66)*s0 x (H*s0+48); footer=QML space3+controlLarge.
// Draw at (tx,ty), size=(bufferSize/surfaceScale)*s/s0, then monitor scale.
constexpr double stripScale = 0.36;
constexpr double stripGap = 66.0;
constexpr std::string_view stripNamespace = "quickshell-workspace-strip";
constexpr std::string_view backdropNamespace = "quickshell-workspace-backdrop";
constexpr std::string_view curtainNamespace = "quickshell-lock-curtain";

bool isCameraOwnedLayer(PHLLS surface) noexcept {
    return surface && (surface->m_namespace == stripNamespace || surface->m_namespace == backdropNamespace);
}

HANDLE handle = nullptr;
std::array<CFunctionHook *, 5> hooks{};
RenderWorkspace originalRender = nullptr;
DamageBox originalBox = nullptr;
DamageRegion originalRegion = nullptr;
ShouldRender originalShouldRender = nullptr;
RenderLayer originalLayer = nullptr;
bool initialized = false;
bool unloading = false;
bool capturing = false;
PHLWORKSPACE captureWorkspace;
CHyprSignalListener preChecks, preRender, postRender, removedMonitor, destroyedMonitor, lockListener;
SP<Config::Values::CIntValue> gapValue;
SP<Config::Values::CFloatValue> scaleValue;
SP<Config::Values::CColorValue> colorValue;
const std::string passName = "CQSCameraPassElement";
constexpr std::array<const char *, 8> commands = {"open", "pan", "land", "close", "slide_lock", "slide_capture", "slide_unlock", "slide_end"};

enum class CameraState { CLOSED, OPENING, OVERVIEW, PANNING, LANDING };
const char *stateName(CameraState state) noexcept {
    switch (state) {
    case CameraState::OPENING:
        return "opening";
    case CameraState::OVERVIEW:
        return "overview";
    case CameraState::PANNING:
        return "panning";
    case CameraState::LANDING:
        return "landing";
    default:
        return "closed";
    }
}

struct Camera {
    bool active = false;
    bool ready = false;
    bool rendered = false;
    bool savedScanoutBlock = false;
    CameraState state = CameraState::CLOSED;
    QSCamera::Animation animation;
    PHLMONITORREF monitor;
    Vector2D size, pixelSize;
    double monitorScale = 1.0;
    double gap = 66.0;
    double overviewScale = 0.36;
    CHyprColor background{0xFF101713};
    std::string monitorName;
    std::array<SP<Render::IFramebuffer>, 10> plates;
    std::array<bool, 10> visible{};
} camera;

double nowMs() noexcept { return std::chrono::duration<double, std::milli>(Time::steadyNow().time_since_epoch()).count(); }

void emitEvent() noexcept {
    if (!g_pEventManager)
        return;
    try {
        // Fixed-buffer numeric formatting avoids locale-dependent decimal
        // separators.
        // Leave room for the expanded numeric payload and a monitor name.
        std::array<char, 512> buffer{};
        char *cursor = buffer.data();
        const auto append = [&](std::string_view value) {
            if (value.size() > static_cast<size_t>(buffer.data() + buffer.size() - cursor))
                return false;
            std::memcpy(cursor, value.data(), value.size());
            cursor += value.size();
            return true;
        };
        if (!append(stateName(camera.state)))
            return;
        const double time = nowMs();
        const bool running = camera.animation.running;
        const Transform from = running ? camera.animation.from : camera.animation.current;
        const Transform target = running ? camera.animation.target : camera.animation.current;
        const int duration = camera.animation.durationMs;
        const int elapsed = running ? static_cast<int>(std::clamp(time - camera.animation.startMs, 0.0, static_cast<double>(duration)))
                                    : camera.animation.durationMs;
        for (double value : {camera.animation.current.scale, camera.animation.current.tx, camera.animation.current.ty}) {
            if (!append(","))
                return;
            const auto result = std::to_chars(cursor, buffer.data() + buffer.size(), value, std::chars_format::fixed, 3);
            if (result.ec != std::errc{})
                return;
            cursor = result.ptr;
        }
        // The monitor name stays fifth so older overlay builds keep parsing.
        if (!append(",") || !append(camera.monitorName))
            return;
        for (double value : {from.scale, from.tx, from.ty, target.scale, target.tx, target.ty}) {
            if (!append(","))
                return;
            const auto result = std::to_chars(cursor, buffer.data() + buffer.size(), value, std::chars_format::fixed, 3);
            if (result.ec != std::errc{})
                return;
            cursor = result.ptr;
        }
        for (int value : {duration, elapsed}) {
            if (!append(","))
                return;
            const auto result = std::to_chars(cursor, buffer.data() + buffer.size(), value);
            if (result.ec != std::errc{})
                return;
            cursor = result.ptr;
        }
        if (!append(",backdrop"))
            return;
        std::string data(buffer.data(), cursor);
        g_pEventManager->postEvent({"qscamera", data});
    } catch (...) {
        // IPC delivery is best-effort; allocation failure must not escape a
        // callback.
    }
}

void damage(PHLMONITOR monitor) noexcept {
    if (!monitor || !monitor->enabled() || !monitor->m_output)
        return;
    try {
        monitor->m_damage.damageEntire();
        monitor->scheduleFrame(Aquamarine::IOutput::AQ_SCHEDULE_DAMAGE);
    } catch (...) {
    }
}

void settleWorkspaceAnimations(PHLMONITOR monitor) noexcept {
    if (!monitor || !State::workspaceState())
        return;
    try {
        // Finish Hyprland's hidden workspace slide before handing rendering back.
        for (const auto &ref : State::workspaceState()->workspaceRefs()) {
            auto workspace = ref.lock();
            if (!valid(workspace) || workspace->m_monitor != monitor)
                continue;
            if (workspace->m_renderOffset)
                workspace->m_renderOffset->warp();
            if (workspace->m_alpha)
                workspace->m_alpha->warp();
        }
    } catch (...) {
    }
}

void closeCamera() noexcept {
    if (!camera.active)
        return;
    camera.active = false;
    camera.ready = false;
    camera.rendered = false;
    camera.animation.running = false;
    camera.state = CameraState::CLOSED;
    if (g_pHyprRenderer)
        g_pHyprRenderer->m_directScanoutBlocked = camera.savedScanoutBlock;
    emitEvent();
    auto monitor = camera.monitor.lock();
    camera.monitor.reset();
    if (monitor && monitor->enabled() && monitor->m_output) {
        monitor->m_blurFBDirty = true;
        if (!capturing) {
            try {
                monitor->recheckSolitary();
            } catch (...) {
            }
        }
        damage(monitor);
    }
}

PHLWORKSPACE workspaceByID(int id) noexcept {
    if (!State::workspaceState())
        return nullptr;
    for (const auto &ref : State::workspaceState()->workspaceRefs()) {
        auto workspace = ref.lock();
        if (valid(workspace) && workspace->m_id == id)
            return workspace;
    }
    return nullptr;
}

bool validMonitor(PHLMONITOR monitor) noexcept {
    return monitor && monitor->enabled() && monitor->m_dpmsStatus && monitor->m_output && monitor->m_output->state &&
           !monitor->isMirror() && monitor->m_backgroundOpacity && monitor->m_cursorZoom && monitor->m_zoomAnimProgress &&
           monitor->m_dpmsBlackOpacity && monitor->m_specialDim && monitor->m_specialBlur &&
           monitor->m_transform == WL_OUTPUT_TRANSFORM_NORMAL && monitor->resources() && std::isfinite(monitor->m_scale) &&
           monitor->m_scale > 0 && monitor->m_size.x > 0 && monitor->m_size.y > 0 && monitor->m_pixelSize.x > 0 &&
           monitor->m_pixelSize.y > 0;
}

bool safeDesktop(PHLMONITOR monitor) noexcept {
    if (!validMonitor(monitor) || !g_pHyprRenderer || !Render::GL::g_pHyprOpenGL || !Desktop::windowState() || !State::workspaceState() ||
        !Fullscreen::controller() || !g_pSessionLockManager || g_pSessionLockManager->isSessionLocked() || monitor->m_activeSpecialWorkspace ||
        !valid(monitor->m_activeWorkspace))
        return false;
    // Hyprland's workspace passes dereference their window list without null
    // checks.
    for (const auto &window : Desktop::windowState()->windows()) {
        if (!window)
            return false;
        if (!window->m_isMapped || window->isHidden())
            continue;
        if (!valid(window->m_workspace) || !window->m_workspace->m_alpha || !window->m_workspace->m_renderOffset || !window->wlSurface() ||
            !window->wlSurface()->resource() || !window->m_ruleApplicator)
            return false;
    }
    return true;
}

bool safeFrame(PHLMONITOR monitor) noexcept {
    return safeDesktop(monitor) && monitor->m_size == camera.size && monitor->m_pixelSize == camera.pixelSize && monitor->m_scale == camera.monitorScale;
}

// Capture/arm never renders a desktop. Locked HANDOFF draws only opaque lock
// UI; all desktop captures and sliding passes independently check the lock.
enum class SlideState { IDLE, LOCKING, COVERED, HANDOFF, CAPTURE, ARMED, UNLOCKING };
struct Slide {
    SlideState state = SlideState::IDLE;
    PHLMONITORREF monitor;
    Vector2D size, pixelSize;
    double scale = 1.0;
    std::string monitorName;
    // ty is the scalar slide progress; the other transform fields stay fixed.
    QSCamera::Animation animation;
    int duration = 720;
    bool ready = false, rendered = false, firstFrame = false, savedScanoutBlock = false;
    SP<Render::IFramebuffer> desktop, curtain;
} slide;
bool slideCapturing = false;
SP<CEventLoopTimer> slideTimeout;

bool slideRendering() noexcept {
    return slide.state == SlideState::LOCKING || slide.state == SlideState::COVERED || slide.state == SlideState::UNLOCKING;
}

bool slideComposing() noexcept {
    return slideRendering() || slide.state == SlideState::HANDOFF;
}

void slideEvent(const char *state, const char *reason = nullptr) noexcept {
    if (!g_pEventManager)
        return;
    try {
        std::array<char, 32> number{};
        const auto result = std::to_chars(number.data(), number.data() + number.size(), slide.animation.current.ty, std::chars_format::fixed, 3);
        if (result.ec != std::errc{})
            return;
        std::string data = std::string(state) + "," + std::string(number.data(), result.ptr) + "," + slide.monitorName;
        if (reason)
            data += std::string(",") + reason;
        g_pEventManager->postEvent({"qsslide", data});
    } catch (...) {
    }
}

void endSlide(const char *reason = nullptr) noexcept {
    if (reason)
        slideEvent("failed", reason);
    if (slide.state == SlideState::IDLE)
        return;
    const bool rendered = slideComposing();
    slide.state = SlideState::IDLE;
    slide.ready = slide.rendered = slide.firstFrame = false;
    slide.animation.running = false;
    if (slideTimeout) {
        try { slideTimeout->updateTimeout(std::nullopt); } catch (...) {}
    }
    if (rendered && g_pHyprRenderer)
        g_pHyprRenderer->m_directScanoutBlocked = slide.savedScanoutBlock;
    try {
        if (Render::GL::g_pHyprOpenGL)
            Render::GL::g_pHyprOpenGL->makeEGLCurrent();
        slide.desktop.reset();
        slide.curtain.reset();
    } catch (...) {
    }
    slideEvent("done");
    auto monitor = slide.monitor.lock();
    slide.monitor.reset();
    if (monitor) {
        monitor->m_blurFBDirty = true;
        if (!capturing && monitor->enabled() && monitor->m_output) {
            try { monitor->recheckSolitary(); } catch (...) {}
        }
        damage(monitor);
    }
}

bool safeSlideDesktop(PHLMONITOR monitor) noexcept {
    if (!safeDesktop(monitor))
        return false;
    // The native full-composition path also walks special workspace refs.
    for (const auto &ref : State::workspaceState()->workspaces()) {
        auto workspace = ref.lock();
        if (!workspace || !workspace->m_alpha || !workspace->m_renderOffset)
            return false;
    }
    return true;
}

bool safeSlideMonitor(PHLMONITOR monitor) noexcept {
    return !unloading && validMonitor(monitor) && g_pSessionLockManager && g_pHyprRenderer && Render::GL::g_pHyprOpenGL &&
           monitor == slide.monitor && monitor->m_size == slide.size && monitor->m_pixelSize == slide.pixelSize && monitor->m_scale == slide.scale;
}

PHLLS findCurtain(PHLMONITOR monitor) noexcept {
    if (!validMonitor(monitor))
        return nullptr;
    try {
        for (const auto &layers : monitor->m_layerSurfaceLayers) {
            for (const auto &ref : layers) {
                auto surface = ref.lock();
                if (!surface || surface->m_monitor != monitor || surface->m_namespace != curtainNamespace || !surface->m_mapped || !surface->aliveAndVisible())
                    continue;
                auto wlSurface = surface->wlSurface();
                auto resource = wlSurface ? wlSurface->resource() : nullptr;
                if (!resource || !resource->m_current.buffer || resource->m_current.scale <= 0)
                    continue;
                const auto texture = resource->m_current.texture;
                if (texture && texture->ok() && texture->m_size.x > 0 && texture->m_size.y > 0 &&
                    std::isfinite(texture->m_size.x) && std::isfinite(texture->m_size.y))
                    return surface;
            }
        }
    } catch (...) {
        endSlide("curtain-lookup-failed");
    }
    return nullptr;
}

struct SlideCaptureGuard {
    PHLMONITOR monitor;
    bool feedback, shader, blur;
    explicit SlideCaptureGuard(PHLMONITOR mon) : monitor(mon), feedback(g_pHyprRenderer->m_bBlockSurfaceFeedback),
        shader(g_pHyprRenderer->m_renderData.blockScreenShader), blur(mon->m_blurFBShouldRender) {
        capturing = slideCapturing = true;
        g_pHyprRenderer->m_bBlockSurfaceFeedback = true;
        monitor->m_blurFBDirty = monitor->m_blurFBShouldRender = true;
    }
    ~SlideCaptureGuard() noexcept {
        capturing = slideCapturing = false;
        g_pHyprRenderer->m_bBlockSurfaceFeedback = feedback;
        g_pHyprRenderer->m_renderData.blockScreenShader = shader;
        monitor->m_blurFBShouldRender = blur;
        monitor->m_blurFBDirty = true;
    }
};

bool captureSlide(PHLMONITOR monitor, bool lockImage) {
    if (!safeSlideMonitor(monitor) || (lockImage ? !g_pSessionLockManager->isSessionLocked() : !safeSlideDesktop(monitor)))
        return false;
    // This reference lives only through endRender/clear; the armed slide owns
    // pixels, never a client texture or a lock-surface resource.
    auto lockSurface = lockImage ? g_pSessionLockManager->getSessionLockSurfaceForMonitor(monitor->m_id).lock() : nullptr;
    if (lockImage) {
        auto protocol = lockSurface ? lockSurface->surface.lock() : nullptr;
        auto resource = protocol ? protocol->surface() : nullptr;
        if (!lockSurface || !lockSurface->mapped || !resource || !resource->m_current.buffer || !resource->m_current.texture || !resource->m_current.texture->ok())
            return false;
    }
    auto &fb = lockImage ? slide.curtain : slide.desktop;
    Render::GL::g_pHyprOpenGL->makeEGLCurrent();
    if (!fb)
        fb = g_pHyprRenderer->createFB(lockImage ? "qsslide lock copy" : "qsslide live desktop");
    if (!fb || (!fb->isAllocated() && !fb->alloc(static_cast<int>(slide.pixelSize.x), static_cast<int>(slide.pixelSize.y), DRM_FORMAT_ABGR8888)) ||
        !fb->isAllocated() || !fb->getTexture() || !fb->getTexture()->ok())
        return false;
    fb->setImageDescription(monitor->workBufferImageDescription());
    SlideCaptureGuard guard(monitor);
    CRegion fullDamage{CBox{Vector2D{}, slide.pixelSize}};
    bool begun = false;
    try {
        begun = (g_pHyprRenderer.get()->*RendererAccess::begin())(monitor, fullDamage, Render::RENDER_MODE_FULL_FAKE, nullptr, fb, false);
        if (!begun)
            return false;
        g_pHyprRenderer->draw(CClearPassElement::SClearData{CHyprColor{0, 0, 0, 1}});
        if (lockImage)
            (g_pHyprRenderer.get()->*RendererAccess::lockSurface())(lockSurface, monitor, Time::steadyNow());
        else if (safeSlideDesktop(monitor))
            originalRender(g_pHyprRenderer.get(), monitor, monitor->m_activeWorkspace, Time::steadyNow(), CBox{Vector2D{}, slide.pixelSize});
        else {
            begun = false;
            g_pHyprRenderer->endRender();
            return false;
        }
        g_pHyprRenderer->m_renderData.blockScreenShader = true;
        begun = false;
        g_pHyprRenderer->endRender();
        g_pHyprRenderer->m_renderPass.clear();
        return true;
    } catch (...) {
        g_pHyprRenderer->m_renderPass.clear();
        if (begun) {
            try { g_pHyprRenderer->endRender(); } catch (...) {}
        }
        return false;
    }
}

class CQSSlidePassElement final : public IPassElement {
  public:
    std::vector<UP<IPassElement>> draw() noexcept override {
        try {
            auto monitor = slide.monitor.lock();
            if (slide.state == SlideState::HANDOFF && safeSlideMonitor(monitor)) {
                // The native renderer permits desktop frames until the first
                // lock buffer is submitted. Cover that interval with lock UI
                // only; no desktop capture or texture survives this state.
                g_pHyprRenderer->disableScissor();
                glClearColor(0, 0, 0, 1);
                glClear(GL_COLOR_BUFFER_BIT);
                auto layer = findCurtain(monitor);
                auto surface = layer && layer->wlSurface() ? layer->wlSurface()->resource() : nullptr;
                auto texture = surface ? surface->m_current.texture : nullptr;
                if (texture && texture->ok()) {
                    Render::GL::CHyprOpenGLImpl::STextureRenderData data;
                    data.damage = &g_pHyprRenderer->m_renderData.damage;
                    data.surface = surface;
                    Render::GL::g_pHyprOpenGL->renderTexture(texture, CBox{Vector2D{}, slide.pixelSize}, data);
                }
                return {};
            }
            if (!slideRendering() || !slide.ready || !safeSlideMonitor(monitor) || !safeSlideDesktop(monitor)) {
                endSlide("unsafe-output-frame");
                return {};
            }
            auto layer = slide.state == SlideState::UNLOCKING ? nullptr : findCurtain(monitor);
            auto surface = layer && layer->wlSurface() ? layer->wlSurface()->resource() : nullptr;
            auto curtainTexture = surface ? surface->m_current.texture : (slide.curtain ? slide.curtain->getTexture() : nullptr);
            const auto desktopTexture = slide.desktop ? slide.desktop->getTexture() : nullptr;
            if (!desktopTexture || !desktopTexture->ok() || !curtainTexture || !curtainTexture->ok()) {
                endSlide("missing-curtain-or-desktop");
                return {};
            }
            const auto geometry = slideGeometry(slide.animation.current.ty, slide.size.x, slide.size.y);
            const auto d = geometry.desktop;
            g_pHyprRenderer->disableScissor();
            glClearColor(0, 0, 0, 1);
            glClear(GL_COLOR_BUFFER_BIT);
            Render::GL::CHyprOpenGLImpl::STextureRenderData data;
            data.damage = &g_pHyprRenderer->m_renderData.damage;
            CBox desktop{d.tx, d.ty, slide.size.x * d.scale, slide.size.y * d.scale};
            desktop.scale(slide.scale);
            Render::GL::g_pHyprOpenGL->renderTexture(desktopTexture, desktop, data);
            CBox curtain{0, geometry.curtainY, slide.size.x, slide.size.y};
            curtain.scale(slide.scale);
            data.surface = surface;
            Render::GL::g_pHyprOpenGL->renderTexture(curtainTexture, curtain, data);
            slide.rendered = true;
        } catch (...) {
            endSlide("output-render-failed");
        }
        return {};
    }
    bool needsLiveBlur() override { return false; }
    bool needsPrecomputeBlur() override { return false; }
    bool disableSimplification() override { return true; }
    bool undiscardable() override { return true; }
    std::optional<CBox> boundingBox() override { return CBox{Vector2D{}, slide.size}; }
    CRegion opaqueRegion() override { return slideComposing() ? CRegion{CBox{Vector2D{}, slide.size}} : CRegion{}; }
    ePassElementType type() override { return EK_CUSTOM; }
    const char *passName() override { return "CQSSlidePassElement"; }
};

void slidePreChecks(PHLMONITOR monitor) noexcept {
    if (slide.state == SlideState::IDLE || unloading)
        return;
    try {
        if (!slide.monitor) {
            endSlide("monitor-gone");
            return;
        }
        if (monitor != slide.monitor)
            return;
        if (!safeSlideMonitor(monitor)) {
            endSlide("monitor-changed");
            return;
        }
        if (g_pSessionLockManager->isSessionLocked()) {
            if (slide.state == SlideState::HANDOFF) {
                if (g_pSessionLockManager->clientLocked() || g_pSessionLockManager->shallConsiderLockMissing())
                    endSlide();
                else {
                    g_pHyprRenderer->m_directScanoutBlocked = true;
                    monitor->m_solitaryClient.reset();
                    damage(monitor);
                }
            } else if (slideRendering())
                endSlide();
            return;
        }
        if (slide.state == SlideState::HANDOFF) {
            endSlide();
            return;
        }
        if (slide.state == SlideState::CAPTURE) {
            endSlide("unlock-before-capture");
            return;
        }
        if (slide.state == SlideState::ARMED) {
            slideTimeout->updateTimeout(std::nullopt);
            slide.savedScanoutBlock = g_pHyprRenderer->m_directScanoutBlocked;
            slide.state = SlideState::UNLOCKING;
            slide.firstFrame = true;
            slide.animation.current = {1, 0, 1};
            slideEvent("unlocking");
        }
        if (!safeSlideDesktop(monitor)) {
            endSlide("desktop-unavailable");
            return;
        }
        g_pHyprRenderer->m_directScanoutBlocked = true;
        monitor->m_solitaryClient.reset();
        damage(monitor);
    } catch (...) {
        endSlide("prechecks-failed");
    }
}

void slidePreRender(PHLMONITOR monitor) noexcept {
    if (unloading || capturing || slide.state == SlideState::IDLE || monitor != slide.monitor)
        return;
    try {
        slide.ready = false;
        if (!safeSlideMonitor(monitor)) {
            endSlide("monitor-changed");
            return;
        }
        if (slide.state == SlideState::HANDOFF)
            return;
        if (slide.state == SlideState::CAPTURE) {
            if (!captureSlide(monitor, true)) {
                endSlide("lock-copy-failed");
                return;
            }
            slide.state = SlideState::ARMED;
            slideTimeout->updateTimeout(std::chrono::seconds(2));
            slideEvent("armed");
            return;
        }
        if (!slideRendering())
            return;
        if (!safeSlideDesktop(monitor)) {
            endSlide();
            return;
        }
        const bool finished = !slide.firstFrame && slide.animation.sample(nowMs());
        if (!slide.firstFrame && (finished || (slide.state == SlideState::UNLOCKING && !slide.animation.running))) {
            if (slide.state == SlideState::UNLOCKING) {
                endSlide();
                return;
            }
            slide.state = SlideState::COVERED;
            slideTimeout->updateTimeout(std::chrono::seconds(2));
            slideEvent("covered");
        }
        if (!captureSlide(monitor, false)) {
            endSlide("desktop-copy-failed");
            return;
        }
        slide.ready = true;
    } catch (...) {
        endSlide("capture-failed");
    }
}

void slidePostRender() noexcept {
    if (!slideRendering() || capturing || !slide.rendered)
        return;
    slide.rendered = false;
    try {
        auto monitor = slide.monitor.lock();
        if (!safeSlideMonitor(monitor) || !safeSlideDesktop(monitor)) {
            endSlide();
            return;
        }
        const auto now = Time::steadyNow();
        const auto notify = [&](SP<CWLSurfaceResource> resource) {
            if (resource)
                resource->breadthfirst([&](SP<CWLSurfaceResource> child, const Vector2D &, void *) {
                    if (child)
                        child->presentFeedback(now, monitor);
                }, nullptr);
        };
        const auto notifyView = [&](const auto &view) {
            if (view && view->aliveAndVisible() && view->wlSurface())
                notify(view->wlSurface()->resource());
        };
        const auto notifyPopups = [&](SP<Desktop::View::CPopup> head) {
            if (head)
                head->breadthfirst([&](SP<Desktop::View::CPopup> popup, void *) {
                    if (popup && !popup->inert())
                        notifyView(popup);
                }, nullptr);
        };
        for (const auto &window : Desktop::windowState()->windows()) {
            if (window && window->m_isMapped && !window->isHidden() &&
                (window->m_workspace == monitor->m_activeWorkspace || (window->m_pinned && window->m_monitor == monitor))) {
                notifyView(window);
                notifyPopups(window->m_popupHead);
            }
        }
        for (const auto &layers : monitor->m_layerSurfaceLayers) {
            for (const auto &ref : layers) {
                auto layer = ref.lock();
                if (!layer || isCameraOwnedLayer(layer))
                    continue;
                notifyView(layer);
                notifyPopups(layer->m_popupHead);
            }
        }
        if (slide.firstFrame) {
            slide.firstFrame = false;
            slide.animation.retarget({1, 0, 0}, slide.duration, nowMs());
        }
        damage(monitor);
    } catch (...) {
        endSlide("feedback-failed");
    }
}

bool directFrame(PHLMONITOR monitor) noexcept {
    if (!monitor || !valid(monitor->m_activeWorkspace))
        return false;
    const int id = monitor->m_activeWorkspace->m_id;
    if (id < 1 || id > 10)
        return false;
    const auto target = aligned(id, camera.size.x, camera.gap);
    const auto current = camera.animation.current;
    return current.scale == 1.0 && current.tx == target.tx && current.ty == 0.0;
}

struct WorkspaceGuard {
    PHLMONITOR monitor;
    PHLWORKSPACE workspace, savedActive;
    bool savedVisible = false, savedForce = false;
    float savedAlpha = 0;
    Vector2D savedOffset;
    bool savedFeedback = false, savedShader = false, savedBlurShouldRender = false;

    WorkspaceGuard(PHLMONITOR mon, PHLWORKSPACE ws) noexcept : monitor(mon), workspace(ws), savedActive(mon->m_activeWorkspace) {
        savedFeedback = g_pHyprRenderer->m_bBlockSurfaceFeedback;
        savedShader = g_pHyprRenderer->m_renderData.blockScreenShader;
        savedBlurShouldRender = monitor->m_blurFBShouldRender;
        monitor->m_blurFBDirty = true;
        monitor->m_blurFBShouldRender = true;
        g_pHyprRenderer->m_bBlockSurfaceFeedback = true;
        capturing = true;
        captureWorkspace = ws;
        monitor->m_activeWorkspace = ws;
        if (!ws)
            return;
        savedVisible = ws->m_visible;
        savedForce = ws->m_forceRendering;
        savedAlpha = ws->m_alpha->value();
        savedOffset = ws->m_renderOffset->value();
        ws->m_visible = true;
        ws->m_forceRendering = true;
        // Modify only sampled values; keep goals, timers and callbacks untouched.
        ws->m_alpha->value() = 1.F;
        ws->m_renderOffset->value() = Vector2D{};
    }
    ~WorkspaceGuard() noexcept {
        if (workspace) {
            workspace->m_visible = savedVisible;
            workspace->m_forceRendering = savedForce;
            if (workspace->m_alpha)
                workspace->m_alpha->value() = savedAlpha;
            if (workspace->m_renderOffset)
                workspace->m_renderOffset->value() = savedOffset;
        }
        monitor->m_activeWorkspace = valid(savedActive) ? savedActive : nullptr;
        g_pHyprRenderer->m_bBlockSurfaceFeedback = savedFeedback;
        g_pHyprRenderer->m_renderData.blockScreenShader = savedShader;
        // The next capture/real frame must rebuild blur from its own background.
        monitor->m_blurFBDirty = true;
        monitor->m_blurFBShouldRender = savedBlurShouldRender;
        captureWorkspace.reset();
        capturing = false;
        if (!camera.active && monitor->enabled() && monitor->m_output) {
            try {
                monitor->recheckSolitary();
            } catch (...) {
            }
        }
    }
};

PHLLS findCameraLayer(PHLMONITOR monitor, std::string_view name) noexcept {
    if (unloading || !camera.active || !monitor || monitor != camera.monitor)
        return nullptr;
    try {
        for (const auto &layers : monitor->m_layerSurfaceLayers) {
            for (const auto &ref : layers) {
                auto surface = ref.lock();
                if (!isCameraOwnedLayer(surface) || surface->m_monitor != monitor || surface->m_namespace != name ||
                    !surface->m_mapped || !surface->aliveAndVisible())
                    continue;
                auto wlSurface = surface->wlSurface();
                auto resource = wlSurface ? wlSurface->resource() : nullptr;
                if (resource && resource->m_current.buffer)
                    return surface;
            }
        }
    } catch (...) {
        endSlide("hook-failed");
        closeCamera();
    }
    return nullptr;
}

PHLLS findStrip(PHLMONITOR monitor) noexcept { return findCameraLayer(monitor, stripNamespace); }

PHLLS findBackdrop(PHLMONITOR monitor) noexcept { return findCameraLayer(monitor, backdropNamespace); }

void renderBackdrop(PHLMONITOR monitor) noexcept {
    if (!monitor || !g_pHyprRenderer || !Render::GL::g_pHyprOpenGL)
        return;
    try {
        auto surface = findBackdrop(monitor);
        auto wlSurface = surface ? surface->wlSurface() : nullptr;
        auto resource = wlSurface ? wlSurface->resource() : nullptr;
        if (!resource || !resource->m_current.buffer)
            return;
        const auto &state = resource->m_current;
        auto texture = state.texture;
        if (!texture || !texture->ok() || state.scale <= 0 || !std::isfinite(texture->m_size.x) ||
            !std::isfinite(texture->m_size.y) || texture->m_size.x <= 0 || texture->m_size.y <= 0)
            return;
        const auto current = camera.animation.current;
        const double alpha = std::clamp((1.0 - current.scale) / (1.0 - stripScale), 0.0, 1.0);
        if (alpha <= 0.0)
            return;
        CBox box{Vector2D{}, camera.size};
        box.scale(camera.monitorScale);
        Render::GL::CHyprOpenGLImpl::STextureRenderData data;
        data.damage = &g_pHyprRenderer->m_renderData.damage;
        data.a = alpha;
        data.surface = resource;
        Render::GL::g_pHyprOpenGL->renderTexture(texture, box, data);
    } catch (...) {
        endSlide("hook-failed");
        closeCamera();
    }
}

void renderStrip(PHLMONITOR monitor) noexcept {
    if (!monitor || !g_pHyprRenderer || !Render::GL::g_pHyprOpenGL)
        return;
    try {
        auto surface = findStrip(monitor);
        auto wlSurface = surface ? surface->wlSurface() : nullptr;
        auto resource = wlSurface ? wlSurface->resource() : nullptr;
        if (!resource || !resource->m_current.buffer)
            return;
        const auto &state = resource->m_current;
        auto texture = state.texture;
        if (!texture || !texture->ok() || state.scale <= 0 || !std::isfinite(texture->m_size.x) ||
            !std::isfinite(texture->m_size.y) || texture->m_size.x <= 0 || texture->m_size.y <= 0)
            return;
        const auto current = camera.animation.current;
        const double alpha = std::clamp((1.0 - current.scale) / (1.0 - stripScale), 0.0, 1.0);
        if (alpha <= 0.0)
            return;
        const Vector2D logicalSize = texture->m_size / state.scale;
        CBox box{Vector2D{current.tx, current.ty}, logicalSize * (current.scale / stripScale)};
        box.scale(camera.monitorScale);
        Render::GL::CHyprOpenGLImpl::STextureRenderData data;
        data.damage = &g_pHyprRenderer->m_renderData.damage;
        data.a = alpha;
        data.surface = resource;
        Render::GL::g_pHyprOpenGL->renderTexture(texture, box, data);
    } catch (...) {
        endSlide("hook-failed");
        closeCamera();
    }
}

// Native aligned frames and layer-unmap snapshots also call renderLayer.
// Camera-owned layers must never leak into an untransformed fadeout snapshot.
void hookLayer(void *self, PHLLS surface, PHLMONITOR monitor, const Time::steady_tp &now, bool popups, bool lockscreen) noexcept {
    if (!self || !originalLayer || !surface || !monitor)
        return;
    try {
        // Camera-owned layers are only ever composited by the camera pass, so
        // never let the normal renderer draw it (even for the frames between
        // the camera closing and quickshell unmapping the surface).
        if (!unloading && (isCameraOwnedLayer(surface) || surface->m_namespace == curtainNamespace))
            return;
        if (slideCapturing && (!surface->aliveAndVisible() || !surface->wlSurface() || !surface->wlSurface()->resource()))
            return;
        originalLayer(self, surface, monitor, now, popups, lockscreen);
    } catch (...) {
        endSlide("hook-failed");
        closeCamera();
    }
}

void renderLayers(PHLMONITOR monitor, int layer, const Time::steady_tp &now, bool popups = false) {
    for (const auto &ref : monitor->m_layerSurfaceLayers[layer]) {
        auto surface = ref.lock();
        if (!surface || isCameraOwnedLayer(surface) || !surface->aliveAndVisible() || !surface->wlSurface() ||
            !surface->wlSurface()->resource())
            continue;
        (g_pHyprRenderer.get()->*RendererAccess::layer())(surface, monitor, now, popups, false);
    }
}

void renderPlate(PHLMONITOR monitor, int index, const Time::steady_tp &now) {
    auto workspace = workspaceByID(index + 1);
    // Workspaces owned by another output cannot be rendered at this output's
    // coordinates.
    if (workspace && (workspace->m_monitor != monitor || !workspace->m_alpha || !workspace->m_renderOffset))
        workspace.reset();
    auto &fb = camera.plates[index];
    if (!fb)
        fb = g_pHyprRenderer->createFB("qscamera plate");
    if (!fb) {
        closeCamera();
        return;
    }
    if (!fb->isAllocated() && !fb->alloc(static_cast<int>(camera.pixelSize.x), static_cast<int>(camera.pixelSize.y), DRM_FORMAT_ABGR8888)) {
        closeCamera();
        return;
    }
    if (!fb->isAllocated() || !fb->getTexture()) {
        closeCamera();
        return;
    }
    fb->setImageDescription(monitor->workBufferImageDescription());
    WorkspaceGuard guard(monitor, workspace);
    CRegion fullDamage{CBox{Vector2D{}, camera.pixelSize}};
    bool begun = false;
    try {
        // The public helper uses beginSimple, which cannot provide normal workspace
        // blur.
        begun = (g_pHyprRenderer.get()->*RendererAccess::begin())(monitor, fullDamage, Render::RENDER_MODE_FULL_FAKE, nullptr, fb, false);
        if (!begun) {
            closeCamera();
            return;
        }
        g_pHyprRenderer->draw(CClearPassElement::SClearData{camera.background});
        (g_pHyprRenderer.get()->*RendererAccess::background())(monitor);
        renderLayers(monitor, 0, now);
        g_pHyprRenderer->renderFadeouts(monitor, Desktop::FADEOUT_PLANE_LAYER_BACKGROUND);
        renderLayers(monitor, 1, now);
        g_pHyprRenderer->renderFadeouts(monitor, Desktop::FADEOUT_PLANE_LAYER_BOTTOM);
        if (workspace) {
            if (g_pHyprRenderer->preBlurQueued(monitor))
                g_pHyprRenderer->m_renderPass.add(makeUnique<CPreBlurElement>());
            const auto method =
                Fullscreen::controller()->hasFullscreen(workspace) ? RendererAccess::fullscreen() : RendererAccess::windows();
            (g_pHyprRenderer.get()->*method)(monitor, workspace, now);
            for (const auto &window : Desktop::windowState()->windows()) {
                if (!window || !window->m_isMapped || window->isHidden() || !window->m_pinned || !window->m_isFloating)
                    continue;
                if (g_pHyprRenderer->shouldRenderWindow(window, monitor))
                    (g_pHyprRenderer.get()->*RendererAccess::window())(window, monitor, now, true, Render::RENDER_PASS_ALL, false, false);
            }
        }
        for (int layer = 0; layer < 2; ++layer)
            renderLayers(monitor, layer, now, true);
        g_pHyprRenderer->m_renderData.blockScreenShader = true;
        // Never retry a partially completed endRender: its transform stack may
        // already have been popped when a native allocation fails.
        begun = false;
        g_pHyprRenderer->endRender();
        camera.visible[index] = true;
    } catch (...) {
        g_pHyprRenderer->m_renderPass.clear();
        if (begun) {
            try {
                g_pHyprRenderer->endRender();
            } catch (...) {
            }
        }
        closeCamera();
    }
}

class CQSCameraPassElement final : public IPassElement {
  public:
    std::vector<UP<IPassElement>> draw() override {
        if (!camera.active || !camera.ready || !g_pHyprRenderer || !Render::GL::g_pHyprOpenGL)
            return {};
        try {
            auto monitor = camera.monitor.lock();
            if (!safeFrame(monitor)) {
                closeCamera();
                return {};
            }
            const auto color = g_pHyprRenderer->getConvertedColor(camera.background);
            g_pHyprRenderer->disableScissor();
            glClearColor(color.r, color.g, color.b, 1.F);
            glClear(GL_COLOR_BUFFER_BIT);
            renderBackdrop(monitor);
            for (int i = 0; i < 10; ++i) {
                auto &fb = camera.plates[i];
                if (!camera.visible[i] || !fb || !fb->isAllocated() || !fb->getTexture())
                    continue;
                const auto current = camera.animation.current;
                CBox box{current.tx + i * (camera.size.x + camera.gap) * current.scale, current.ty, camera.size.x * current.scale,
                         camera.size.y * current.scale};
                box.scale(camera.monitorScale);
                Render::GL::CHyprOpenGLImpl::STextureRenderData textureData;
                textureData.damage = &g_pHyprRenderer->m_renderData.damage;
                Render::GL::g_pHyprOpenGL->renderTexture(fb->getTexture(), box, textureData);
            }
            renderStrip(monitor);
        } catch (...) {
            closeCamera();
        }
        return {};
    }
    bool needsLiveBlur() override { return false; }
    bool needsPrecomputeBlur() override { return false; }
    bool disableSimplification() override { return true; }
    bool undiscardable() override { return true; }
    std::optional<CBox> boundingBox() override { return CBox{Vector2D{}, camera.size}; }
    CRegion opaqueRegion() override { return camera.active ? CRegion{CBox{Vector2D{}, camera.size}} : CRegion{}; }
    ePassElementType type() override { return EK_CUSTOM; }
    const char *passName() override { return "CQSCameraPassElement"; }
};

void renderUpperLayers(PHLMONITOR monitor, const Time::steady_tp &now) {
    monitor->m_blurFBDirty = true;
    monitor->m_blurFBShouldRender = true;
    if (g_pHyprRenderer->preBlurQueued(monitor))
        g_pHyprRenderer->m_renderPass.add(makeUnique<CPreBlurElement>());
    renderLayers(monitor, 2, now);
    g_pHyprRenderer->renderFadeouts(monitor, Desktop::FADEOUT_PLANE_LAYER_TOP);
    renderLayers(monitor, 3, now);
    g_pHyprRenderer->renderFadeouts(monitor, Desktop::FADEOUT_PLANE_LAYER_OVERLAY);
    for (int layer = 2; layer < 4; ++layer)
        renderLayers(monitor, layer, now, true);
    g_pHyprRenderer->renderFadeouts(monitor, Desktop::FADEOUT_PLANE_POPUP);
    (g_pHyprRenderer.get()->*RendererAccess::dragIcon())(monitor, now);
}

void hookRender(void *self, PHLMONITOR monitor, PHLWORKSPACE workspace, const Time::steady_tp &now, const CBox &geometry) noexcept {
    if (!self || !monitor || !originalRender)
        return;
    try {
        if (!unloading && slide.state == SlideState::HANDOFF && monitor == slide.monitor && !capturing && safeSlideMonitor(monitor)) {
            g_pHyprRenderer->m_renderPass.add(makeUnique<CQSSlidePassElement>());
            return;
        }
        if (!unloading && slideRendering() && monitor == slide.monitor && !capturing) {
            if (slide.ready && safeSlideMonitor(monitor) && safeSlideDesktop(monitor)) {
                g_pHyprRenderer->m_renderPass.add(makeUnique<CQSSlidePassElement>());
                return;
            }
            endSlide("unsafe-workspace-frame");
        }
        if (camera.active && monitor == camera.monitor && !capturing)
            camera.rendered = true;
        if (!unloading && camera.active && camera.ready && monitor == camera.monitor && !capturing && !directFrame(monitor)) {
            if (safeFrame(monitor)) {
                g_pHyprRenderer->m_renderPass.add(makeUnique<CQSCameraPassElement>());
                renderUpperLayers(monitor, now);
                return;
            }
            closeCamera();
        }
        originalRender(self, monitor, valid(workspace) ? workspace : nullptr, now, geometry);
    } catch (...) {
        endSlide("hook-failed");
        closeCamera();
    }
}

void hookDamageBox(void *self, const CBox &box) noexcept {
    if (!self || !originalBox)
        return;
    try {
        if (!unloading && slideComposing() && self == slide.monitor.lock().get())
            damage(slide.monitor.lock());
        else if (!unloading && camera.active && self == camera.monitor.lock().get())
            damage(camera.monitor.lock());
        else
            originalBox(self, box);
    } catch (...) {
        endSlide("hook-failed");
        closeCamera();
    }
}

void hookDamageRegion(void *self, const pixman_region32_t *region) noexcept {
    if (!self || !region || !originalRegion)
        return;
    try {
        if (!unloading && slideComposing() && self == slide.monitor.lock().get())
            damage(slide.monitor.lock());
        else if (!unloading && camera.active && self == camera.monitor.lock().get())
            damage(camera.monitor.lock());
        else
            originalRegion(self, region);
    } catch (...) {
        endSlide("hook-failed");
        closeCamera();
    }
}

bool hookShouldRender(void *self, PHLWINDOW window, PHLMONITOR monitor) noexcept {
    if (!self || !window || !monitor || !originalShouldRender)
        return false;
    try {
        if (slideCapturing && monitor == slide.monitor) {
            if (!window->m_isMapped || window->isHidden() || !valid(window->m_workspace) || !window->wlSurface() || !window->wlSurface()->resource())
                return false;
            if (window->m_pinned)
                return window->m_monitor == monitor;
            return window->m_workspace == monitor->m_activeWorkspace && originalShouldRender(self, window, monitor);
        }
        if (capturing && monitor == camera.monitor) {
            if (!window->m_isMapped || window->isHidden() || !valid(window->m_workspace) || !window->wlSurface() ||
                !window->wlSurface()->resource())
                return false;
            if (window->m_pinned)
                return window->m_monitor == monitor;
            return captureWorkspace && window->m_workspace == captureWorkspace && originalShouldRender(self, window, monitor);
        }
        return originalShouldRender(self, window, monitor);
    } catch (...) {
        endSlide("hook-failed");
        closeCamera();
        return false;
    }
}

void onPreChecks(PHLMONITOR monitor) noexcept {
    slidePreChecks(monitor);
    if (!camera.active || unloading)
        return;
    try {
        if (!camera.monitor) {
            closeCamera();
            return;
        }
        if (monitor != camera.monitor)
            return;
        if (!safeFrame(monitor)) {
            closeCamera();
            return;
        }
        // Prevent the full-screen shortcut from bypassing renderWorkspace.
        g_pHyprRenderer->m_directScanoutBlocked = true;
        monitor->m_solitaryClient.reset();
        damage(monitor);
    } catch (...) {
        endSlide("hook-failed");
        closeCamera();
    }
}

void onPreRender(PHLMONITOR monitor) noexcept {
    slidePreRender(monitor);
    if (!camera.active || unloading || capturing || monitor != camera.monitor)
        return;
    try {
        camera.ready = false;
        if (!safeFrame(monitor)) {
            closeCamera();
            return;
        }
        if (camera.animation.sample(nowMs())) {
            if (camera.state == CameraState::LANDING) {
                emitEvent();
                settleWorkspaceAnimations(monitor);
                closeCamera();
                return;
            }
            camera.state = CameraState::OVERVIEW;
            emitEvent();
        }
        camera.visible.fill(false);
        if (!directFrame(monitor)) {
            Render::GL::g_pHyprOpenGL->makeEGLCurrent();
            const auto now = Time::steadyNow();
            for (int i = 0; i < 10 && camera.active; ++i) {
                if (visible(i + 1, camera.size.x, camera.size.y, camera.gap, camera.animation.current))
                    renderPlate(monitor, i, now);
            }
        }
        camera.ready = camera.active;
    } catch (...) {
        endSlide("hook-failed");
        closeCamera();
    }
}

void notifyVisibleClients() noexcept {
    auto monitor = camera.monitor.lock();
    if (!camera.active || !camera.ready || !safeFrame(monitor))
        return;
    try {
        const auto now = Time::steadyNow();
        const auto notify = [&](SP<Desktop::View::CWLSurface> surface) {
            if (!surface || !surface->resource())
                return;
            surface->resource()->breadthfirst(
                [&](SP<CWLSurfaceResource> resource, const Vector2D &, void *) {
                    if (resource)
                        resource->presentFeedback(now, monitor);
                },
                nullptr);
        };
        const auto notifyPopups = [&](SP<Desktop::View::CPopup> head) {
            if (!head)
                return;
            head->breadthfirst(
                [&](SP<Desktop::View::CPopup> popup, void *) {
                    if (popup && !popup->inert() && popup->aliveAndVisible())
                        notify(popup->wlSurface());
                },
                nullptr);
        };
        if (auto strip = findStrip(monitor))
            notify(strip->wlSurface());
        if (auto backdrop = findBackdrop(monitor))
            notify(backdrop->wlSurface());
        if (directFrame(monitor))
            return;
        // Fake renders suppress feedback. Send it once after real composition,
        // otherwise inactive clients waiting for wl_surface.frame would freeze.
        for (const auto &window : Desktop::windowState()->windows()) {
            if (!window || !window->m_isMapped || window->isHidden() || !valid(window->m_workspace))
                continue;
            const auto id = window->m_workspace->m_id;
            if ((window->m_pinned && window->m_monitor == monitor) ||
                (window->m_workspace->m_monitor == monitor && id >= 1 && id <= 10 && camera.visible[id - 1])) {
                notify(window->wlSurface());
                notifyPopups(window->m_popupHead);
            }
        }
        for (int layer = 0; layer < 2; ++layer) {
            for (const auto &ref : monitor->m_layerSurfaceLayers[layer]) {
                auto surface = ref.lock();
                if (surface && !isCameraOwnedLayer(surface) && surface->aliveAndVisible()) {
                    notify(surface->wlSurface());
                    notifyPopups(surface->m_popupHead);
                }
            }
        }
    } catch (...) {
        endSlide("hook-failed");
        closeCamera();
    }
}

const char *command(int operation, int id, int duration) noexcept {
    if (!initialized || unloading)
        return "plugin is disabled";
    if (operation == 3) {
        closeCamera();
        return nullptr;
    }
    if (id < 1 || id > 10 || duration < 0 || duration > 60000)
        return "workspace must be 1..10 and duration must be 0..60000 ms";
    try {
        if (operation == 0) {
            endSlide();
            closeCamera();
            auto monitor = Desktop::focusState() ? Desktop::focusState()->monitor() : nullptr;
            if (!validMonitor(monitor))
                return "no supported focused monitor";
            camera.monitor = monitor;
            camera.size = monitor->m_size;
            camera.pixelSize = monitor->m_pixelSize;
            camera.monitorScale = monitor->m_scale;
            camera.monitorName = monitor->m_name;
            if (!safeFrame(monitor)) {
                camera.monitor.reset();
                return "monitor/workspace unavailable, special workspace active, or "
                       "session locked";
            }
            if (gapValue->value() != static_cast<int>(stripGap)) {
                camera.monitor.reset();
                return "workspace strip requires gap=66";
            }
            camera.gap = stripGap;
            camera.overviewScale = scaleValue->value();
            if (!std::isfinite(camera.overviewScale))
                camera.overviewScale = 0.36;
            camera.overviewScale = std::clamp(camera.overviewScale, 0.05, 1.0);
            camera.background = CHyprColor(colorValue->value());
            camera.background.a = 1.0;
            Render::GL::g_pHyprOpenGL->makeEGLCurrent();
            for (auto &fb : camera.plates)
                fb.reset();
            camera.animation = {};
            camera.animation.current = aligned(id, camera.size.x, camera.gap);
            camera.savedScanoutBlock = g_pHyprRenderer->m_directScanoutBlocked;
            camera.active = true;
            g_pHyprRenderer->m_directScanoutBlocked = true;
            camera.state = CameraState::OPENING;
        } else if (!camera.active)
            return nullptr;
        else if (!safeFrame(camera.monitor.lock())) {
            closeCamera();
            return "camera monitor became unavailable";
        } else
            camera.state = operation == 1 ? CameraState::PANNING : CameraState::LANDING;

        const double time = nowMs();
        const Transform target = operation == 2 ? aligned(id, camera.size.x, camera.gap)
                                                : overview(id, camera.size.x, camera.size.y, camera.gap, camera.overviewScale);
        camera.animation.retarget(target, duration, time);
        emitEvent();
        if (duration == 0) {
            if (operation == 2) {
                settleWorkspaceAnimations(camera.monitor.lock());
                closeCamera();
            } else {
                camera.state = CameraState::OVERVIEW;
                emitEvent();
            }
        }
        damage(camera.monitor.lock());
        return nullptr;
    } catch (...) {
        endSlide("hook-failed");
        closeCamera();
        return "camera could not allocate or render safely";
    }
}

const char *slideCommand(int operation, int duration) noexcept {
    const auto fail = [](const char *reason) {
        endSlide(reason);
        return reason;
    };
    try {
        if (!initialized || unloading || !slideTimeout)
            return fail("plugin-disabled");
        if (operation == 7) {
            endSlide();
            return nullptr;
        }
        if (duration < 0 || duration > 60000)
            return fail("invalid-duration");
        auto monitor = Desktop::focusState() ? Desktop::focusState()->monitor() : nullptr;
        if (!validMonitor(monitor) || !g_pSessionLockManager)
            return fail("no-supported-monitor");
        const bool locked = g_pSessionLockManager->isSessionLocked();
        if (operation == 4 ? locked : !locked)
            return fail(operation == 4 ? "session-locked" : "session-not-locked");
        if (operation == 4 && (!safeSlideDesktop(monitor) || !findCurtain(monitor)))
            return fail("no-mapped-curtain-or-desktop");
        endSlide();
        closeCamera();
        slide.monitorName = monitor->m_name;
        slide.monitor = monitor;
        slide.size = monitor->m_size;
        slide.pixelSize = monitor->m_pixelSize;
        slide.scale = monitor->m_scale;
        slide.duration = duration;
        slide.animation = {};
        slide.animation.current = {1, 0, operation == 4 ? 0.0 : 1.0};
        slide.state = operation == 4 ? SlideState::LOCKING : SlideState::CAPTURE;
        if (operation == 4) {
            slide.savedScanoutBlock = g_pHyprRenderer->m_directScanoutBlocked;
            g_pHyprRenderer->m_directScanoutBlocked = true;
            slide.animation.retarget({1, 0, 1}, duration, nowMs());
            slideEvent("locking");
            if (duration == 0) {
                slide.state = SlideState::COVERED;
                slideTimeout->updateTimeout(std::chrono::seconds(2));
                slideEvent("covered");
            }
        } else {
            // Also bound capture requests that never get a rendered frame.
            slideTimeout->updateTimeout(std::chrono::seconds(2));
        }
        damage(monitor);
        return nullptr;
    } catch (...) {
        return fail("command-failed");
    }
}

int luaSlideCommand(lua_State *lua, int operation) noexcept {
    if (!lua)
        return 0;
    int duration = 720;
    if (operation == 4 || operation == 6) {
        int validDuration = 0;
        const auto value = lua_isnoneornil(lua, 1) ? 720 : lua_tointegerx(lua, 1, &validDuration);
        if ((!lua_isnoneornil(lua, 1) && !validDuration) || value < 0 || value > 60000) {
            endSlide("invalid-duration");
            lua_pushboolean(lua, false);
            return 1;
        }
        duration = static_cast<int>(value);
    }
    lua_pushboolean(lua, slideCommand(operation, duration) == nullptr);
    return 1;
}
int luaSlideLock(lua_State *lua) noexcept { return luaSlideCommand(lua, 4); }
int luaSlideCapture(lua_State *lua) noexcept { return luaSlideCommand(lua, 5); }
int luaSlideUnlock(lua_State *lua) noexcept { return luaSlideCommand(lua, 6); }
int luaSlideEnd(lua_State *lua) noexcept { return luaSlideCommand(lua, 7); }

SDispatchResult dispatchSlide(int operation, std::string_view args) noexcept {
    try {
        while (!args.empty() && args.front() == ' ')
            args.remove_prefix(1);
        int duration = 720;
        if (!args.empty() && (operation == 4 || operation == 6)) {
            const auto result = std::from_chars(args.data(), args.data() + args.size(), duration);
            if (result.ec != std::errc{}) {
                endSlide("invalid-duration");
                return {.success = false, .error = "invalid duration"};
            }
            args.remove_prefix(result.ptr - args.data());
        }
        while (!args.empty() && args.front() == ' ')
            args.remove_prefix(1);
        if (!args.empty()) {
            endSlide("unexpected-arguments");
            return {.success = false, .error = "unexpected arguments"};
        }
        if (const auto error = slideCommand(operation, duration))
            return {.success = false, .error = error};
        return {};
    } catch (...) {
        endSlide("dispatcher-failed");
        return {.success = false, .error = {}};
    }
}

int luaCommand(lua_State *lua, int operation) noexcept {
    if (!lua)
        return 0;
    int id = 1, duration = 0;
    if (operation != 3) {
        int validID = 0, validDuration = 0;
        const auto luaID = lua_tointegerx(lua, 1, &validID);
        const auto luaDuration = lua_isnoneornil(lua, 2) ? 0 : lua_tointegerx(lua, 2, &validDuration);
        if (!validID || luaID < 1 || luaID > 10 || (!lua_isnoneornil(lua, 2) && !validDuration) || luaDuration < 0 || luaDuration > 60000) {
            lua_pushboolean(lua, false);
            return 1;
        }
        id = static_cast<int>(luaID);
        duration = static_cast<int>(luaDuration);
    }
    // A boolean result avoids Lua longjmp/error unwinding through C++ frames.
    lua_pushboolean(lua, command(operation, id, duration) == nullptr);
    return 1;
}
int luaOpen(lua_State *lua) noexcept { return luaCommand(lua, 0); }
int luaPan(lua_State *lua) noexcept { return luaCommand(lua, 1); }
int luaLand(lua_State *lua) noexcept { return luaCommand(lua, 2); }
int luaClose(lua_State *lua) noexcept { return luaCommand(lua, 3); }

SDispatchResult dispatch(int operation, std::string_view args) noexcept {
    try {
        int id = 1, duration = 0;
        const auto parse = [&](int &number) {
            while (!args.empty() && args.front() == ' ')
                args.remove_prefix(1);
            const auto result = std::from_chars(args.data(), args.data() + args.size(), number);
            if (result.ec != std::errc{})
                return false;
            args.remove_prefix(result.ptr - args.data());
            return true;
        };
        if (operation != 3) {
            if (!parse(id))
                return {.success = false, .error = "expected workspaceId [durationMs]"};
            while (!args.empty() && args.front() == ' ')
                args.remove_prefix(1);
            if (!args.empty() && !parse(duration))
                return {.success = false, .error = "invalid duration"};
        }
        while (!args.empty() && args.front() == ' ')
            args.remove_prefix(1);
        if (!args.empty())
            return {.success = false, .error = "unexpected arguments"};
        if (const auto error = command(operation, id, duration))
            return {.success = false, .error = error};
        return {};
    } catch (...) {
        return {.success = false, .error = {}};
    }
}

void cleanup() noexcept {
    unloading = true;
    preChecks.reset();
    preRender.reset();
    postRender.reset();
    removedMonitor.reset();
    destroyedMonitor.reset();
    lockListener.reset();
    endSlide();
    if (slideTimeout && g_pEventLoopManager) {
        try { g_pEventLoopManager->removeTimer(slideTimeout); } catch (...) {}
    }
    slideTimeout.reset();
    closeCamera();
    if (g_pHyprRenderer) {
        try {
            g_pHyprRenderer->m_renderPass.removeAllOfType(passName);
            g_pHyprRenderer->m_renderPass.removeAllOfType("CQSSlidePassElement");
        } catch (...) {
        }
    }
    for (auto &hook : hooks) {
        if (!hook)
            continue;
        try {
            if (!hook->unhook())
                std::fputs("[qscamera] hook unhook failed; asking the hook manager to remove it\n", stderr);
        } catch (...) {
        }
        try {
            HyprlandAPI::removeFunctionHook(handle, hook);
        } catch (...) {
        }
        hook = nullptr;
    }
    if (Render::GL::g_pHyprOpenGL) {
        try {
            Render::GL::g_pHyprOpenGL->makeEGLCurrent();
            for (auto &fb : camera.plates)
                fb.reset();
        } catch (...) {
        }
    }
    for (const char *name : commands) {
        try {
            HyprlandAPI::removeLuaFunction(handle, "qscamera", name);
        } catch (...) {
        }
        try {
            HyprlandAPI::removeDispatcher(handle, std::string("qscamera:") + name);
        } catch (...) {
        }
    }
    originalRender = nullptr;
    originalBox = nullptr;
    originalRegion = nullptr;
    originalShouldRender = nullptr;
    originalLayer = nullptr;
    gapValue.reset();
    scaleValue.reset();
    colorValue.reset();
    initialized = false;
}

bool createHook(int index, const char *symbol, const void *replacement) {
    const auto matches = HyprlandAPI::findFunctionsByName(handle, symbol);
    const SFunctionMatch *match = nullptr;
    for (const auto &candidate : matches) {
        if (candidate.signature != symbol || !candidate.address)
            continue;
        if (match)
            return false;
        match = &candidate;
    }
    if (!match)
        return false;
    hooks[index] = HyprlandAPI::createFunctionHook(handle, match->address, replacement);
    return hooks[index] != nullptr;
}
} // namespace

APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE pluginHandle) {
    handle = pluginHandle;
    unloading = false;
    try {
        const bool success = [&]() {
            const char *serverHash = __hyprland_api_get_hash();
            const char *clientHash = __hyprland_api_get_client_hash();
            if (!handle || !serverHash || !clientHash || std::strcmp(serverHash, clientHash) != 0 || !g_pHyprRenderer ||
                g_pHyprRenderer->type() != Render::IHyprRenderer::RT_GL || !Event::bus() || !Config::mgr() || !g_pEventLoopManager || !g_pSessionLockManager)
                return false;
            // Exact 0.56.2 symbols: never hook the first fuzzy name match.
            if (!createHook(0,
                            "_ZN6Render13IHyprRenderer15renderWorkspaceEN9Hyprutils6Memory14C"
                            "SharedPointerIN7Monitor8CMonitorEEENS3_"
                            "I10CWorkspaceEERKNSt6chrono10time_pointINS9_3_V212steady_"
                            "clockENS9_8durationIlSt5ratioILl1ELl1000000000EEEEEERKNS1_"
                            "4Math4CBoxE",
                            reinterpret_cast<const void *>(hookRender)) ||
                !createHook(1, "_ZN7Monitor8CMonitor9addDamageERKN9Hyprutils4Math4CBoxE", reinterpret_cast<const void *>(hookDamageBox)) ||
                !createHook(2, "_ZN7Monitor8CMonitor9addDamageEPK15pixman_region32", reinterpret_cast<const void *>(hookDamageRegion)) ||
                !createHook(3,
                            "_ZN6Render13IHyprRenderer18shouldRenderWindowEN9Hyprutil"
                            "s6Memory14CSharedPointerIN7Desktop4View7CWindowEEENS3_"
                            "IN7Monitor8CMonitorEEE",
                            reinterpret_cast<const void *>(hookShouldRender)) ||
                !createHook(4,
                            "_ZN6Render13IHyprRenderer11renderLayerEN9Hyprutils6Memory14CSharedPointerIN7Desktop4View13CLayerSurfaceEEE"
                            "NS3_IN7Monitor8CMonitorEEERKNSt6chrono10time_pointINSB_3_V212steady_clockENSB_8durationIlSt5ratioILl1ELl1000000000EEEEEEbb",
                            reinterpret_cast<const void *>(hookLayer)))
                return false;
            for (auto *hook : hooks) {
                if (!hook->hook())
                    return false;
            }
            originalRender = reinterpret_cast<RenderWorkspace>(hooks[0]->m_original);
            originalBox = reinterpret_cast<DamageBox>(hooks[1]->m_original);
            originalRegion = reinterpret_cast<DamageRegion>(hooks[2]->m_original);
            originalShouldRender = reinterpret_cast<ShouldRender>(hooks[3]->m_original);
            originalLayer = reinterpret_cast<RenderLayer>(hooks[4]->m_original);
            if (!originalRender || !originalBox || !originalRegion || !originalShouldRender || !originalLayer)
                return false;
            gapValue = makeShared<Config::Values::CIntValue>("plugin:qscamera:gap", "world strip gap in logical pixels", 66);
            scaleValue = makeShared<Config::Values::CFloatValue>("plugin:qscamera:overview_scale", "overview camera scale", 0.36F);
            colorValue = makeShared<Config::Values::CColorValue>("plugin:qscamera:bg_col", "opaque camera background", 0xFF101713);
            for (const SP<Config::Values::IValue> &value :
                 {SP<Config::Values::IValue>(gapValue), SP<Config::Values::IValue>(scaleValue), SP<Config::Values::IValue>(colorValue)}) {
                if (!HyprlandAPI::addConfigValueV2(handle, value))
                    return false;
            }
            slideTimeout = makeShared<CEventLoopTimer>(std::nullopt,
                [](SP<CEventLoopTimer>, void *) noexcept { endSlide("hold-or-arm-timeout"); }, nullptr);
            g_pEventLoopManager->addTimer(slideTimeout);
            constexpr std::array<PLUGIN_LUA_FN, 8> luaFunctions{luaOpen, luaPan, luaLand, luaClose, luaSlideLock, luaSlideCapture, luaSlideUnlock, luaSlideEnd};
            for (int i = 0; i < 8; ++i) {
                if (!HyprlandAPI::addLuaFunction(handle, "qscamera", commands[i], luaFunctions[i]) ||
                    !HyprlandAPI::addDispatcherV2(handle, std::string("qscamera:") + commands[i],
                                                  [i](std::string args) { return i < 4 ? dispatch(i, args) : dispatchSlide(i, args); }))
                    return false;
            }
            preChecks = Event::bus()->m_events.render.preChecks.listen(onPreChecks);
            preRender = Event::bus()->m_events.render.pre.listen(onPreRender);
            postRender = Event::bus()->m_events.render.stage.listen([](eRenderStage stage) noexcept {
                if (stage == RENDER_POST)
                    slidePostRender();
                if (stage != RENDER_POST || !camera.active || capturing || !g_pHyprRenderer || !camera.rendered)
                    return;
                camera.rendered = false;
                notifyVisibleClients();
                if (!camera.active)
                    return;
                if (camera.animation.running)
                    emitEvent();
                damage(camera.monitor.lock());
            });
            const auto removed = [](PHLMONITOR monitor) noexcept {
                if (slide.state != SlideState::IDLE && monitor == slide.monitor)
                    endSlide("monitor-removed");
                if (camera.active && monitor == camera.monitor)
                    closeCamera();
            };
            removedMonitor = Event::bus()->m_events.monitor.preRemoved.listen(removed);
            destroyedMonitor = Event::bus()->m_events.monitor.destroyMon.listen(removed);
            if (g_pSessionLockManager)
                lockListener = g_pSessionLockManager->m_events.lock.listen([]() noexcept {
                    if (slide.state == SlideState::LOCKING || slide.state == SlideState::COVERED) {
                        slide.state = SlideState::HANDOFF;
                        slide.animation.running = false;
                        slide.animation.current.ty = 1;
                        slide.ready = slide.rendered = false;
                        try {
                            if (slideTimeout)
                                slideTimeout->updateTimeout(std::nullopt);
                            Render::GL::g_pHyprOpenGL->makeEGLCurrent();
                            slide.desktop.reset();
                        } catch (...) {
                            endSlide("handoff-failed");
                        }
                        slideEvent("handoff");
                        damage(slide.monitor.lock());
                    } else if (slideRendering())
                        endSlide();
                    closeCamera();
                });
            initialized = true;
            return true;
        }();
        if (success)
            return {"qscamera", "Live workspace camera and lock curtain slides for Hyprland 0.56.2", "Quickshell", "0.2.2"};
    } catch (...) {
    }
    cleanup();
    std::fputs("[qscamera] initialization failed; plugin remains disabled (check "
               "build hash, symbols, renderer and registrations)\n",
               stderr);
    return {"qscamera", "DISABLED: incompatible compositor or initialization failure", "Quickshell", "0.2.2"};
}

APICALL EXPORT void PLUGIN_EXIT() { cleanup(); }

// Hyprland expands PLUGIN_* to camelCase exports. Keep those loader entry points
// and provide uppercase aliases for the requested symbol inspection command.
#undef PLUGIN_API_VERSION
#undef PLUGIN_INIT
#undef PLUGIN_EXIT
APICALL EXPORT std::string PLUGIN_API_VERSION() __attribute__((alias("pluginAPIVersion")));
APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE) __attribute__((alias("pluginInit")));
APICALL EXPORT void PLUGIN_EXIT() __attribute__((alias("pluginExit")));
