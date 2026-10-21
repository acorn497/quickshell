#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include <cmath>
#include <cstdio>
#include <cstring>
#include <chrono>
#include <filesystem>
#include <string>
#include <thread>
#include <unordered_set>
#include <vector>

namespace {
HANDLE handle = nullptr;
CFunctionHook* assetPathHook = nullptr;
CFunctionHook* ensureBufferHook = nullptr;
CHyprSignalListener monitorAdded;
CHyprSignalListener monitorPreCommit;
using ResolveAssetPath = std::string (*)(void*, const std::string&);
ResolveAssetPath originalResolveAssetPath = nullptr;
using EnsureBufferPresent = void (*)(void*);
EnsureBufferPresent originalEnsureBufferPresent = nullptr;
using UpdateMatrix = void (*)(Monitor::CMonitor*);
UpdateMatrix updateMatrixFn = nullptr;

// Set by monitor.preCommit, which CMonitorState::commit() emits right before ensureBufferPresent() and CMonitorState::test() never emits.
PHLMONITORREF commitMonitor;
// Monitors that already had their first attached buffer evaluated (raw pointers, only compared).
std::unordered_set<const void*> evaluatedMonitors;

struct RestoredBackground {
    PHLMONITORREF monitor;
    SP<Render::ITexture> texture;
};
std::vector<RestoredBackground> restoredBackgrounds;

struct RendererAccess : Render::IHyprRenderer {
    using IHyprRenderer::beginRender;
    using IHyprRenderer::getBackground;
    using IHyprRenderer::m_backgroundResource;
    using IHyprRenderer::m_backgroundResourceFailed;
    using IHyprRenderer::m_currentBuffer;
    using IHyprRenderer::renderBackground;
    using IHyprRenderer::requestBackgroundResource;
};

void settle(PHLMONITOR monitor) {
    if (!monitor || !monitor->m_zoomAnimProgress)
        return;
    monitor->m_zoomAnimFrameCounter = 5;
    monitor->m_zoomAnimProgress->setValueAndWarp(1.F);
}

void preloadBackground() {
    if (!g_pHyprRenderer)
        return;

    static bool attempted = false;
    if (attempted)
        return;
    attempted = true;

    auto* renderer = static_cast<RendererAccess*>(g_pHyprRenderer.get());
    renderer->requestBackgroundResource();

    // One line in the greeter's Hyprland log (stdout -> /var/cache/gaia-greeter/hyprland.log).
    const auto start    = std::chrono::steady_clock::now();
    const auto deadline = start + std::chrono::milliseconds(150);
    const char* outcome = "timed out";
    while (std::chrono::steady_clock::now() < deadline) {
        const auto resource = renderer->m_backgroundResource;
        if (resource && resource->m_ready.load(std::memory_order_acquire)) {
            outcome = "ready";
            break;
        }
        if (renderer->m_backgroundResourceFailed) {
            outcome = "failed";
            break;
        }
        if (!resource) {
            outcome = "not requested";
            break;
        }
        std::this_thread::sleep_for(std::chrono::milliseconds(1));
    }
    const auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now() - start).count();
    std::fprintf(stderr, "gaia-handoff: background %s after %lld ms\n", outcome, static_cast<long long>(ms));
}

bool backgroundAvailable(const PHLMONITOR& monitor, RendererAccess* renderer) {
    if (monitor->m_background)
        return true;
    const auto resource = renderer->m_backgroundResource;
    return resource && resource->m_ready.load(std::memory_order_acquire);
}

// applyMonitorRule() drops m_background right after the first commit when the pixel size changed; put the texture drawn into the first buffer back
// so the first real frame does not depend on the (already consumed) background resource.
void restoreBackgrounds() {
    for (const auto& entry : restoredBackgrounds) {
        const auto monitor = entry.monitor.lock();
        if (!monitor || !entry.texture || monitor->m_background)
            continue;
        monitor->m_background = entry.texture;
        if (monitor->m_backgroundOpacity)
            monitor->m_backgroundOpacity->setValueAndWarp(1.F);
    }
    restoredBackgrounds.clear();
}

// Renders the background into the swapchain buffer that CMonitorState::ensureBufferPresent() just attached. Returns an empty string on success,
// otherwise the reason it was skipped. Must only be called from inside a commit, before m_output->commit().
std::string preRenderFirstBuffer(const PHLMONITOR& monitor, const SP<Aquamarine::IBuffer>& attached) {
    auto* renderer = static_cast<RendererAccess*>(g_pHyprRenderer.get());
    if (!renderer)
        return "no renderer";
    if (renderer->type() != Render::IHyprRenderer::RT_GL || !Render::GL::g_pHyprOpenGL)
        return "renderer is not GL";
    if (!updateMatrixFn)
        return "updateMatrix unavailable";
    if (renderer->renderData().pMonitor || renderer->m_currentBuffer)
        return "render already in progress";
    if (!attached || !monitor->m_output || !monitor->m_output->swapchain || !monitor->m_output->state)
        return "no output state";
    if (monitor->m_pixelSize.x < 1 || monitor->m_pixelSize.y < 1)
        return "pixel size not set";

    if (!backgroundAvailable(monitor, renderer))
        preloadBackground();
    if (!backgroundAvailable(monitor, renderer))
        return "background not ready";

    // The attached buffer came from next() + rollback(), so next() hands out the same one again. Verify before drawing anything.
    const auto peek = monitor->m_output->swapchain->next(nullptr);
    monitor->m_output->swapchain->rollback();
    if (!peek || peek.get() != attached.get())
        return "swapchain buffer mismatch";

    // m_size/m_transformedSize/the projection matrices are only assigned after this commit; give them the values applyMonitorRule() assigns next.
    const Vector2D transformed = monitor->m_transform % 2 == 1 ? Vector2D{monitor->m_pixelSize.y, monitor->m_pixelSize.x} : monitor->m_pixelSize;
    if (transformed.x < 1 || transformed.y < 1)
        return "transformed size invalid";
    monitor->m_transformedSize = transformed;
    updateMatrixFn(monitor.get());

    CRegion damage{CBox{0.0, 0.0, std::round(transformed.x), std::round(transformed.y)}};

    renderer->m_renderData.mouseZoomFactor    = 1.F;
    renderer->m_renderData.mouseZoomUseMouse  = true;
    renderer->m_renderData.useNearestNeighbor = false;

    // TO_BUFFER leaves the monitor damage ring, needsFrame and the output state's buffer/fences alone; NORMAL would rotate the damage ring.
    const bool began = renderer->beginRender(monitor, damage, Render::RENDER_MODE_TO_BUFFER);
    if (!began) {
        if (renderer->m_currentBuffer)
            monitor->m_output->swapchain->rollback();
        renderer->m_currentBuffer = nullptr;
        renderer->m_renderData.pMonitor.reset();
        return "beginRender failed";
    }

    const bool sameBuffer = renderer->m_currentBuffer.get() == attached.get();
    bool       drawn      = false;
    if (sameBuffer) {
        try {
            if (!monitor->m_background)
                monitor->m_background = renderer->getBackground(monitor);
            if (monitor->m_background && monitor->m_backgroundOpacity)
                monitor->m_backgroundOpacity->setValueAndWarp(1.F);
            renderer->renderBackground(monitor);
            drawn = true;
        } catch (...) {
        }
    }

    // endRender() must always run once beginRender() succeeded: it ends the GL pass and clears the renderer's per-frame state.
    bool ended = false;
    try {
        renderer->endRender();
        ended = true;
    } catch (...) {
    }
    monitor->m_output->swapchain->rollback(); // beginRender() consumed a buffer through next(); stock Hyprland keeps the counter unchanged here

    if (!ended)
        return "endRender threw";
    if (!sameBuffer)
        return "swapchain buffer mismatch";
    if (!drawn)
        return "drawing threw";

    // TO_BUFFER hands no in-fence to the output state, so make sure the GPU is done before KMS scans the buffer out.
    glFinish();

    if (monitor->m_background)
        restoredBackgrounds.push_back({monitor, monitor->m_background});
    if (g_pEventLoopManager)
        g_pEventLoopManager->doLater([] { restoreBackgrounds(); });
    return {};
}

void hookEnsureBufferPresent(void* thisptr) {
    const auto monitor = commitMonitor.lock();
    commitMonitor.reset();

    // Not a commit() of a known monitor (test(), or an unrelated caller): stock behaviour.
    if (!monitor || !monitor->m_output || !monitor->m_output->state || &monitor->m_state != thisptr || evaluatedMonitors.contains(monitor.get())) {
        originalEnsureBufferPresent(thisptr);
        return;
    }

    const auto before = monitor->m_output->state->state().buffer;
    originalEnsureBufferPresent(thisptr);
    const auto after = monitor->m_output->state->state().buffer;

    if (!monitor->m_output->state->state().enabled) {
        // Not the real first commit (output still disabled); look again on the next one.
        std::fprintf(stderr, "gaia-handoff: first commit pre-render skipped: output not enabled\n");
        return;
    }

    evaluatedMonitors.insert(monitor.get());
    std::fprintf(stderr, "gaia-handoff: first commit on %s: buffer present before ensureBufferPresent: %s\n", monitor->m_name.c_str(), before ? "yes" : "no");

    if (!after) {
        std::fprintf(stderr, "gaia-handoff: first commit pre-render skipped: no buffer attached\n");
        return;
    }

    std::string reason;
    try {
        reason = preRenderFirstBuffer(monitor, after);
    } catch (...) {
        reason = "exception";
    }
    if (reason.empty())
        std::fprintf(stderr, "gaia-handoff: first commit pre-rendered on %s (%dx%d)\n", monitor->m_name.c_str(), static_cast<int>(monitor->m_pixelSize.x),
                     static_cast<int>(monitor->m_pixelSize.y));
    else
        std::fprintf(stderr, "gaia-handoff: first commit pre-render skipped: %s\n", reason.c_str());
}

std::string hookResolveAssetPath(void* thisptr, const std::string& filename) {
    if (filename.starts_with("wall")) {
        std::error_code error;
        constexpr char path[] = "/usr/share/gaia-greeter/handoff-wall.png";
        if (std::filesystem::exists(path, error) && !error)
            return path;
    }
    return originalResolveAssetPath(thisptr, filename);
}

const SFunctionMatch* findUniqueFunction(const std::vector<SFunctionMatch>& matches, const char* symbol) {
    const SFunctionMatch* match = nullptr;
    for (const auto& candidate : matches) {
        if (candidate.signature != symbol || !candidate.address)
            continue;
        if (match)
            return nullptr;
        match = &candidate;
    }
    return match;
}

CFunctionHook* installHook(const char* symbol, const void* replacement) {
    const auto matches = HyprlandAPI::findFunctionsByName(handle, symbol);
    const auto match   = findUniqueFunction(matches, symbol);
    if (!match)
        return nullptr;
    const auto hook = HyprlandAPI::createFunctionHook(handle, match->address, replacement);
    if (!hook || !hook->hook())
        return nullptr;
    return hook;
}

bool createHook(const char* symbol) {
    assetPathHook = installHook(symbol, reinterpret_cast<const void*>(hookResolveAssetPath));
    if (!assetPathHook)
        return false;
    originalResolveAssetPath = reinterpret_cast<ResolveAssetPath>(assetPathHook->m_original);
    return originalResolveAssetPath != nullptr;
}

// Optional: any failure leaves Hyprland's own first-commit behaviour (black buffer) and the rest of the plugin untouched.
const char* installFirstCommitPreRender() {
    constexpr char ensureSymbol[] = "_ZN7Monitor13CMonitorState19ensureBufferPresentEv";
    constexpr char matrixSymbol[] = "_ZN7Monitor8CMonitor12updateMatrixEv";

    const auto matrixMatches = HyprlandAPI::findFunctionsByName(handle, matrixSymbol);
    const auto matrixMatch   = findUniqueFunction(matrixMatches, matrixSymbol);
    if (!matrixMatch)
        return "updateMatrix symbol not found";
    updateMatrixFn = reinterpret_cast<UpdateMatrix>(matrixMatch->address);

    ensureBufferHook = installHook(ensureSymbol, reinterpret_cast<const void*>(hookEnsureBufferPresent));
    if (!ensureBufferHook || !ensureBufferHook->m_original) {
        ensureBufferHook = nullptr;
        updateMatrixFn   = nullptr;
        return "ensureBufferPresent hook unavailable";
    }
    originalEnsureBufferPresent = reinterpret_cast<EnsureBufferPresent>(ensureBufferHook->m_original);
    monitorPreCommit            = Event::bus()->m_events.monitor.preCommit.listen([](PHLMONITOR monitor) { commitMonitor = monitor; });
    return nullptr;
}
} // namespace

APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE pluginHandle) {
    handle = pluginHandle;
    const char* serverHash = __hyprland_api_get_hash();
    const char* clientHash = __hyprland_api_get_client_hash();
    constexpr char symbol[] = "_ZN6Render13IHyprRenderer16resolveAssetPathERKNSt7__cxx1112basic_stringIcSt11char_traitsIcESaIcEEE";
    if (!handle || !serverHash || !clientHash || std::strcmp(serverHash, clientHash) != 0 || !Event::bus() || !State::monitorState() ||
        !createHook(symbol)) {
        // The config already enabled the logo wallpaper; without the redirect Hyprland would show its own.
        HyprlandAPI::invokeHyprctlCommand("eval", "hl.config({ misc = { disable_hyprland_logo = true } })");
        return {"gaia-handoff", "DISABLED: incompatible compositor or missing hook", "Gaia", "1.0"};
    }
    if (const char* failure = installFirstCommitPreRender())
        std::fprintf(stderr, "gaia-handoff: first commit pre-render disabled: %s\n", failure);
    monitorAdded = Event::bus()->m_events.monitor.added.listen([](PHLMONITOR monitor) {
        restoreBackgrounds();
        settle(monitor);
        preloadBackground();
    });
    for (const auto& monitor : State::monitorState()->monitors()) {
        settle(monitor);
        preloadBackground();
    }
    return {"gaia-handoff", "Greeter monitor handoff support", "Gaia", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    monitorAdded.reset();
    monitorPreCommit.reset();
    commitMonitor.reset();
    restoredBackgrounds.clear();
    evaluatedMonitors.clear();
    assetPathHook = nullptr;
    ensureBufferHook = nullptr;
    originalResolveAssetPath = nullptr;
    originalEnsureBufferPresent = nullptr;
    updateMatrixFn = nullptr;
    handle = nullptr;
}

#undef PLUGIN_API_VERSION
#undef PLUGIN_INIT
#undef PLUGIN_EXIT
APICALL EXPORT std::string PLUGIN_API_VERSION() __attribute__((alias("pluginAPIVersion")));
APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE) __attribute__((alias("pluginInit")));
APICALL EXPORT void PLUGIN_EXIT() __attribute__((alias("pluginExit")));
