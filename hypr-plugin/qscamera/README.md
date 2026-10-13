# qscamera

A small workspace camera plugin built against Hyprland **0.56.2**. It uses the
framebuffer/pass approach from hyprexpo at commit `b6e0805`, ported to the
installed renderer, monitor, workspace state and Lua APIs. See [LICENSE](LICENSE).

The focused monitor at `open()` becomes a horizontal strip of workspace plates
1 through 10. Each plate is the monitor's full logical size, with live windows,
decorations, wallpaper and bottom layers. Only plates intersecting the screen
are rendered, at full output resolution, on every frame. Top and overlay layer
surfaces, including the bar and a transparent QML input/carry-ghost window,
remain above the plates at their normal size. A dedicated static QML strip
texture carries the plate-attached graphics and is composited with the plates. The plugin owns no input handlers, gestures,
workspace switching, window movement or QML code.

For monitor size `W × H`, workspace `i` occupies world x `(i-1)(W+gap)`.
Its on-screen logical box is:

```text
(tx + (i-1)(W+gap)*scale, ty, W*scale, H*scale)
```

At `scale=1`, `tx=-(i-1)(W+gap)`, `ty=0`, the plate fills the monitor.
When this is the real active workspace, qscamera uses the original workspace
renderer directly: the aligned endpoint follows normal rendering without an
extra texture resampling step. Intermediate frames use full-resolution plate
framebuffers. Overview centres the requested plate horizontally and vertically.

## Plate-attached overlay strip

The shell owns `WorkspaceCameraStrip.qml` next to `WorkspaceCamera.qml` and
passes it the camera state. This transparent, click-through `PanelWindow` uses
namespace **`quickshell-workspace-strip`**, top layer, top/left anchors only,
no keyboard focus, an empty input region, and `ExclusionMode.Ignore`. It maps
only after an active plugin event confirms the camera session, and unmaps when
landing starts or the plugin reports closed. Fallback mode never maps it.

The shared geometry contract uses **10 plates**, **gap = 66 logical pixels**,
and the fixed strip authoring scale **s0 = 0.36**:

```text
plate i world box = ((i-1)*(W+66), 0, W, H), i=1..10
strip pixel (u,v) = world (u/0.36,v/0.36)
stripFooter = Tokens.space3 + Tokens.controlLarge = 12 + 36 = 48
stripWidth = (10*W + 9*66)*0.36
stripHeight = H*0.36 + 48
screen box = (tx, ty, stripWidth*s/0.36, stripHeight*s/0.36)
alpha = clamp((1-s)/(1-0.36), 0, 1)
```

`W` and `H` are monitor logical dimensions, and `tx`, `ty` are monitor-local.
The strip has no bar/top inset. QML rounds the requested surface dimensions up
to whole logical pixels; for `1920 x 1080`, content is `7125.84 x 436.8`, with a
`7126 x 437` requested surface. That adds transparent padding without rescaling
content. Borders, selection rings, incoming/reflow/swap outlines, size labels
and footer markers retain the existing overview colours, token widths and
radii. The texture is static with respect to camera motion; changes to selection,
clients or drop plans repaint it without following IPC animation transforms.

While active, qscamera searches all four layer lists on its camera monitor for a
mapped, visible surface with that exact namespace and a committed buffer. The
normal layer helpers skip it. A fifth hook on the exact `renderLayer` symbol
also suppresses it in native aligned frames and layer-unmap snapshots; the
latter prevents an untransformed fadeout snapshot during landing. Outside camera
mode, layer rendering is unchanged.

After the live plates, the camera pass draws the current surface texture with
the **same sampled camera transform in the same frame**. Actual logical texture
size is `texture->m_size / wl_surface buffer scale`, never the requested QML size
or the compositor layer geometry. The box is converted to physical pixels with
the monitor scale, just like the plate boxes. Missing surface, buffer, texture,
invalid size or invalid surface scale skips the strip for that frame; caught
render failures close the camera. The skipped surface receives frame and
presentation feedback after real composition, including aligned frames at
`s=1`, where the strip is fully transparent.

The main camera window handles clicks in the transformed footer below each
plate to land that workspace. The strip itself handles no input. IPC transform
prediction remains only for pointer hit-testing and carry ghost placement;
fallback borders, markers and input retain their existing path.

### Large surface limits

The installed LayerShell headers expose unsigned 32-bit size requests and no
explicit maximum dimension. Quickshell's [PanelWindow documentation](https://quickshell.org/docs/v0.3.1/types/Quickshell/PanelWindow/)
only specifies forcing the monitor size when opposite anchors are used; this
strip uses top and left only. Its [layer surface implementation](https://github.com/quickshell-mirror/quickshell/blob/master/src/wayland/wlr_layershell/surface.cpp)
clamps unconstrained requests to a minimum of 1, with no explicit upper bound.
Hyprland 0.56.2's [layer arrangement](https://github.com/hyprwm/Hyprland/blob/v0.56.2/src/render/Renderer.cpp)
uses the requested positive width without a monitor-width clamp for left-only
anchoring. These are source observations, not a live acceptance test.

A roughly 7150-pixel-wide surface has **not been mapped or tested** here. Qt,
Wayland buffer allocation, fractional scaling, and GPU texture/render-target
limits still need a disposable compositor test. The physical buffer grows with
the output scale. If the surface is clamped, QML content beyond the actual buffer
is clipped: the plugin draws the smaller actual texture at its normal world
scale rather than stretching it to cover ten plates. Later workspace overlays
or footer content can therefore be missing; there is no tiling/recovery path.
If no valid texture arrives, plates still render and the strip is omitted.

## Blurred wallpaper backdrop

`WorkspaceCameraBackdrop.qml` supplies the opaque, click-through monitor-sized
layer **`quickshell-workspace-backdrop`**. Its shared `WorkspaceBackdropContent`
decodes the current wallpaper at quarter size, applies `FastBlur` radius 64,
and tints it with the opaque shell background colour at 0.35 opacity. Missing
or unloaded wallpaper leaves that same opaque colour; QML fallback mode uses
the shared content above its existing opaque background rectangle.

The camera pass keeps its opaque `bg_col` clear, draws the backdrop immediately
after the clear and before the plates, then draws the strip. The backdrop box
is the full monitor, scaled only by output scale; it does not follow the camera
transform. Its alpha uses the strip ramp `clamp((1-s)/(1-0.36), 0, 1)` so a late
texture does not pop at the aligned endpoint. Missing or invalid buffers/textures
leave the clear colour visible. The normal layer helpers and `renderLayer`
hook exclude both camera-owned namespaces, including captures and unmap
snapshots. Both surfaces receive frame/presentation feedback after composition,
even in aligned frames where alpha is zero.

Version 0.2.2 appends a `backdrop` capability token to camera events. QML maps
the backdrop only after receiving this token for the current camera session;
the loaded 0.2.1 plugin cannot hide this namespace, so it must never map there.
Version 0.2.2 has **not** undergone nested GPU or visual verification.

## Build

Requires the existing Hyprland development headers and their dependencies, g++
with C++23 support, make and pkg-config. No installation step is needed.

```sh
cd ~/.config/quickshell/hypr-plugin/qscamera
pkg-config --modversion hyprland  # expected: 0.56.2
make clean && make
make check
nm -D --defined-only qscamera.so | grep -E 'PLUGIN_(INIT|EXIT|API_VERSION)'
```

The Makefile builds `qscamera.so` with `g++`, `--no-gnu-unique`, `-std=c++2b`,
`-fPIC`, `-Wall` and `-Wextra`. It suppresses unused-parameter warnings from
installed headers. It has no load, install or lock target.

`make check` runs a standalone test of alignment, overview centring, edge
culling, cubic easing, landing during opening, instant calls and reopen origins.
It also checks slide endpoints, centre scaling, coverage geometry and clamping.
It does not start or connect to a compositor.

Hyprland's headers expand the entry-point macros to `pluginInit`, `pluginExit`
and `pluginAPIVersion`. Those loader exports remain present; uppercase
`PLUGIN_INIT`, `PLUGIN_EXIT` and `PLUGIN_API_VERSION` are aliases at the same
addresses for the inspection command above.

## Load manually

After testing in a disposable nested compositor, the user can load this exact
build into a matching compositor:

```sh
hyprctl plugin load /home/hyprhyunwoo/.config/quickshell/hypr-plugin/qscamera/qscamera.so
```

To replace an already loaded build, the user runs these two commands:

```sh
hyprctl plugin unload /home/hyprhyunwoo/.config/quickshell/hypr-plugin/qscamera/qscamera.so
hyprctl plugin load /home/hyprhyunwoo/.config/quickshell/hypr-plugin/qscamera/qscamera.so
```

These commands are documentation only; building does not execute them. The
plugin checks the full Hyprland/dependency build hash before installing hooks.
A mismatching hash, missing exact symbol, failed hook or failed registration
leaves the plugin disabled, removes installed hooks/callbacks and prints an
initialization failure to stderr. Disabled initialization does not throw an
exception into the compositor. Rebuild after Hyprland or ABI dependency updates.

## Lua API

All functions are registered through `HyprlandAPI::addLuaFunction()` under
`hl.plugin.qscamera`. They return `true` on success (including inactive no-ops)
and `false` on invalid arguments or an unavailable camera. They do not call
`luaL_error()`. Workspace IDs are integers 1..10; duration is an integer
0..60000 milliseconds, optional with default 0.

| Function | Behaviour |
| --- | --- |
| `open(workspaceId, durationMs)` | Activate on the focused monitor, start at 1× aligned to the ID, then zoom to its centred overview. |
| `pan(workspaceId, durationMs)` | Move to that ID's centred overview. Inactive: no-op. |
| `land(workspaceId, durationMs)` | Animate from the sampled current transform to 1× aligned to that ID, then deactivate. Inactive: no-op. |
| `close()` | Immediately deactivate and return to normal rendering. Repeated close: no-op. |

```sh
hyprctl eval 'hl.plugin.qscamera.open(2, 210)'
hyprctl eval 'hl.plugin.qscamera.pan(5, 180)'
# The caller switches the actual workspace at the start of landing.
hyprctl eval 'hl.plugin.qscamera.land(5, 210)'
hyprctl eval 'hl.plugin.qscamera.close()'
```

An `open()` while active closes the old camera and starts a new camera from the
requested 1× origin on the newly focused monitor. `pan()` and `land()` retarget
the camera's current sampled position, including during opening or landing.
They replace the previous destination. Easing is cubic ease-in-out, driven by a
steady clock and sampled at render time. Duration 0 applies the destination and
settle/deactivation immediately. Workspace switching is always the caller's job.

Equivalent dispatchers are `qscamera:open`, `qscamera:pan`, `qscamera:land` with
arguments `workspaceId [durationMs]`, and `qscamera:close` without arguments.
They return a dispatch error for invalid input. Example:

```sh
hyprctl dispatch qscamera:open '2 210'
```

## Live lock curtain slides

The slide API shares the camera plugin but has its own `qsslide` socket2 event.
The camera and slide are mutually exclusive. A successful slide call closes the
camera; camera `open()` ends a slide. Only one focused monitor is controlled.
No slide function initiates a session lock or releases one.

| Lua function / matching `qscamera:` dispatcher | Behaviour |
| --- | --- |
| `slide_lock(durationMs)` | Requires an unlocked, supported focused output and a mapped buffered `quickshell-lock-curtain` layer there. Animate p=0→1; hold covered until session lock, `slide_end`, or a 2-second hold timeout. |
| `slide_unlock(durationMs)` | Requires a locked output. Request a render-hook copy of its lock surface into a plugin-owned FB, then emit `armed`. Start p=1→0 only after the session unlocks. |
| `slide_capture()` | Same copy-and-arm request with the default 720ms unlock duration. |
| `slide_end()` | Stop immediately, free both slide FBs and restore native rendering. |

Duration defaults to 720ms and must be an integer 0..60000. Dispatchers accept
one optional duration for lock/unlock and no arguments for capture/end. Lua
returns true for an accepted request; `armed` confirms the copy actually
completed. Failed calls or frame validation emit `failed` with a short reason.
Requests without a capture frame and armed copies without an unlock expire via
an event-loop timer after 2 seconds. The timer does not depend on monitor frames.

For logical monitor size W×H, `slideGeometry(p,W,H)` clamps p to [0,1], uses
cubic in-out easing and computes:

```text
s = 0.96 + 0.04*(1-p)
desktop = ((1-s)*W/2, p*H+(1-s)*H/2, s*W, s*H)
curtain = (0, (p-1)*H, W, H)
```

Every unlocked frame captures the active monitor composition through the native
workspace renderer into a full-resolution FB, including background/bottom,
windows, top/overlay layers, layer popups and fadeouts. The layer hook always
excludes `quickshell-lock-curtain`, `quickshell-workspace-strip`, and
`quickshell-workspace-backdrop`. The slide
pass clears opaque black, draws the scaled live desktop, then the curtain.
Lock slides use the layer's current texture and forward presentation/frame
feedback to its surface tree and the captured clients once per output frame.

Unlock capture renders only the current mapped session-lock surface into its
own opaque FB through a full fake render, with feedback blocked. The client
surface/texture references and capture pass are released before `armed`;
subsequent unlock frames use only the copied FB. The first unlocked output frame
keeps p=1; animation time starts after that frame, including zero-duration calls.

Session-lock events move a lock slide to a fully covered `handoff`: the desktop
FB is released immediately, and only opaque lock UI (or black if unavailable)
is drawn until the native lock renderer has a safe frame. Other rendering
slides end on lock. Every desktop capture, workspace hook and draw checks the
current lock state independently. Capture
and armed states leave the native lock renderer alone and never render desktop
content. Monitor removal, geometry/scale/DPMS changes, unavailable resources or
caught failures end the slide. Full output damage and scanout blocking apply
while composing an unlocked slide or the opaque lock handoff; normal rendering
is restored on end.

```text
qsslide>>state,p,monitorName[,reason]
```

States: `locking`, `covered`, `handoff`, `armed`, `unlocking`, `done`, `failed`. Events are
transition notifications, separate from camera transforms. `done` is emitted on
completion or termination. IPC is best-effort; QML must retain independent lock
and unlock deadlines. Version 0.2.1 passed nested GPU camera/slide rendering,
a mock session-lock protocol round trip, unlock UI pixel checks, and unload.
That tested 0.2.1 binary is loaded in the real session; 0.2.2 has not undergone
nested GPU verification. User visual confirmation of
the final lock handoff and unlock UI corrections is pending.
A fatal native/GPU crash can terminate the compositor and cannot be recovered
by a QML timer.

## Configuration

Load the plugin before applying these Lua configuration keys:

```lua
hl.config({
    plugin = {
        qscamera = {
            bg_col = "rgb(101713)",
            gap = 66,
            overview_scale = 0.36,
        },
    },
})
```

| Key | Default | Meaning |
| --- | --- | --- |
| `plugin.qscamera.bg_col` | `rgb(101713)` | Opaque camera clear/fallback behind the backdrop and plates. Plate wallpaper retains Hyprland's normal background behaviour. |
| `plugin.qscamera.gap` | `66` | Must be 66 for the shared strip contract; `open()` rejects other values so QML can fall back. |
| `plugin.qscamera.overview_scale` | `0.36` | Overview scale; clamped to 0.05..1, non-finite values fall back to 0.36. |

Values use Hyprland's typed plugin config API (`addConfigValueV2`) and are
sampled on `open()`. A config change takes effect on the next open.

## socket2 events

qscamera posts through `g_pEventManager->postEvent()`:

```text
qscamera>>state,scale,tx,ty,monitorName,fromScale,fromTx,fromTy,toScale,toTx,toTy,durationMs,elapsedMs,backdrop
qscamera>>panning,0.360,-3548.280,345.600,DP-1,0.360,-3521.880,345.600,0.360,-4695.840,345.600,180,32,backdrop
```

States are `opening`, `overview`, `panning`, `landing`, `closed`. The first five
fields retain their original order. The trailing `backdrop` token advertises
camera-owned backdrop rendering in 0.2.2; older consumers can ignore it.
`from*`, `to*` and `durationMs` describe the
current animation segment; while idle, both endpoints are the current transform
and elapsed time equals the segment duration. `elapsedMs` is clamped to the
segment duration while animating. Transform fields always have three decimals;
the two times are integers, and all numbers use a locale-independent decimal
point. Translations are monitor-local logical pixels; QML uses them for input
hit-testing and the carry ghost. Plate-attached graphics use the static strip
contract instead of mirroring these transforms. Events are
emitted on each transition or settle and once per rendered monitor frame while
animating. A settle may produce a final `landing` event immediately followed by
`closed`; instantaneous calls may produce multiple state events without an
intervening frame. `closed` carries the last sampled transform and monitor name.
IPC is best-effort if memory allocation fails. Consumers should accept the last
state event they receive.

## Safety and known limits

- Version 0.2.1 build, camera geometry, nested GPU camera/slide rendering, a mock session-lock
  round trip, unlock UI pixels, and unload survival passed. Real-session visual
  confirmation of the final corrections is pending; see `plans/qscamera-plugin.md`.
  Version 0.2.2 backdrop rendering has not undergone nested GPU or visual checks.
- One camera on one focused output, positive workspace IDs 1..10. Workspaces
  assigned to another output appear as background-only plates; they are never
  moved or created. Missing/removed workspaces are re-queried each frame and
  render wallpaper/background rather than an old snapshot.
- Open rejects mirrored or rotated outputs and active special workspaces.
  Monitor removal, DPMS off, mode/scale/size changes, a special workspace
  opening, session lock, or invalid active workspace closes the camera. Focus
  changes alone do not change its output. A lock listener only deactivates the
  camera; it never initiates a lock or unlock.
- Captures temporarily replace the monitor's active workspace and the selected
  workspace's visibility, force-render flag, sampled alpha and sampled offset.
  A stack guard restores them, surface feedback and screen shader flags, including
  on a C++ exception. Animation goals, timers and callbacks are preserved.
  Visible window/subsurface/popup and lower-layer frame/presentation feedback is sent
  once after the real output frame, so captured inactive clients can repaint.
  A fourth hook, `shouldRenderWindow(window, monitor)`, restricts each capture to
  the selected workspace and local pinned windows, preventing other animated
  workspaces from leaking into a plate. Pinned windows also appear on empty but
  existing workspaces; missing workspaces use the layers-only path.
- Window/layer nulls and missing workspace/surface resources are checked before
  calling native render helpers. No plugin callback deliberately throws. Camera
  math uses fixed storage. Framebuffer creation, native render-pass allocation,
  blur, and IPC enqueueing still allocate; the plugin catches C++ failures at its
  render/API boundaries and deactivates or drops IPC. Native assertions, GPU
  faults and bugs inside Hyprland cannot be caught or ruled out by a build.
- The output is fully damaged and continuously scheduled while active, including
  a settled overview. Full-screen solitary rendering and direct scanout are
  disabled while active and restored on close. The direct-scanout block is a
  renderer-wide flag, so other outputs temporarily lose direct scanout too.
- Up to ten full-resolution RGBA framebuffers are allocated lazily and retained
  until the next open or unload. Rendering live plates is GPU-intensive. HDR,
  output zoom, third-party rendering plugins and GPU error recovery are untested.
  A native workspace transition still in progress at landing follows normal
  compositor rendering after deactivation; callers should allow it to settle.
- Window/background/bottom fadeouts are captured with their native workspace
  passes. Layer-popup fadeouts use the native screen-level popup plane. Special
  workspace overview and `render:xp_mode` semantics are not supported.
- Exit disconnects all six listeners, closes an active camera, removes pending
  camera pass elements, explicitly unhooks/removes all five hooks, releases GPU
  resources with EGL current, and unregisters Lua functions and dispatchers.
  Hyprland's plugin manager owns typed config unregistration. No deferred callback
  retains plugin code after exit.

Porting references: official [0.56.2 renderer](https://github.com/hyprwm/Hyprland/blob/v0.56.2/src/render/Renderer.cpp),
[OpenGL renderer](https://github.com/hyprwm/Hyprland/blob/v0.56.2/src/render/OpenGL.cpp),
and [plugin API](https://github.com/hyprwm/Hyprland/blob/v0.56.2/src/plugins/PluginAPI.cpp).
