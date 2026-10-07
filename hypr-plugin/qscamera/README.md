# qscamera

A small workspace camera plugin built against Hyprland **0.56.2**. It uses the
framebuffer/pass approach from hyprexpo at commit `b6e0805`, ported to the
installed renderer, monitor, workspace state and Lua APIs. See [LICENSE](LICENSE).

The focused monitor at `open()` becomes a horizontal strip of workspace plates
1 through 10. Each plate is the monitor's full logical size, with live windows,
decorations, wallpaper and bottom layers. Only plates intersecting the screen
are rendered, at full output resolution, on every frame. Top and overlay layer
surfaces, including the bar and a transparent QML camera overlay, remain above
the strip at their normal size. The plugin owns no input handlers, gestures,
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
| `plugin.qscamera.bg_col` | `rgb(101713)` | Gap/screen background. Alpha is forced to 1. Wallpaper retains Hyprland's normal background behaviour. |
| `plugin.qscamera.gap` | `66` | World-space gap in logical pixels; clamped to 0..4096. |
| `plugin.qscamera.overview_scale` | `0.36` | Overview scale; clamped to 0.05..1, non-finite values fall back to 0.36. |

Values use Hyprland's typed plugin config API (`addConfigValueV2`) and are
sampled on `open()`. A config change takes effect on the next open.

## socket2 events

qscamera posts through `g_pEventManager->postEvent()`:

```text
qscamera>>state,scale,tx,ty,monitorName,fromScale,fromTx,fromTy,toScale,toTx,toTy,durationMs,elapsedMs
qscamera>>panning,0.360,-3548.280,345.600,DP-1,0.360,-3521.880,345.600,0.360,-4695.840,345.600,180,32
```

States are `opening`, `overview`, `panning`, `landing`, `closed`. The first five
fields retain their original order. `from*`, `to*` and `durationMs` describe the
current animation segment; while idle, both endpoints are the current transform
and elapsed time equals the segment duration. `elapsedMs` is clamped to the
segment duration while animating. Transform fields always have three decimals;
the two times are integers, and all numbers use a locale-independent decimal
point. Translations are monitor-local logical pixels; the QML overlay should
apply the output scale only when converting to physical pixels. Events are
emitted on each transition or settle and once per rendered monitor frame while
animating. A settle may produce a final `landing` event immediately followed by
`closed`; instantaneous calls may produce multiple state events without an
intervening frame. `closed` carries the last sampled transform and monitor name.
IPC is best-effort if memory allocation fails. Consumers should accept the last
state event they receive.

## Safety and known limits

- Build and static checks only have been performed. No plugin load, compositor
  control or session lock was executed. Pixel matching, GPU rendering, live
  application updates and IPC cadence need a disposable compositor test.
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
  camera pass elements, explicitly unhooks/removes all four hooks, releases GPU
  resources with EGL current, and unregisters Lua functions and dispatchers.
  Hyprland's plugin manager owns typed config unregistration. No deferred callback
  retains plugin code after exit.

Porting references: official [0.56.2 renderer](https://github.com/hyprwm/Hyprland/blob/v0.56.2/src/render/Renderer.cpp),
[OpenGL renderer](https://github.com/hyprwm/Hyprland/blob/v0.56.2/src/render/OpenGL.cpp),
and [plugin API](https://github.com/hyprwm/Hyprland/blob/v0.56.2/src/plugins/PluginAPI.cpp).
