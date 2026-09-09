pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Night light: a warm tint over the whole composited output.
//
// Done with Hyprland's decoration:screen_shader rather than a gamma daemon
// (hyprsunset/wlsunset/gammastep) because none of them are installed here, and
// a toggle in the panel that silently does nothing when its daemon is missing
// is worse than no toggle. The shader is a file this repo ships, so the
// feature has no dependency outside the compositor itself.
//
// This owns the option outright - disabling clears it rather than restoring
// whatever was there before. Nothing else in this config sets a screen shader
// and hyprland.lua leaves it unset, so there is nothing to preserve.
//
// State is deliberately not read back from the compositor. hyprctl getoption
// would tell us the path, but not whether *we* set it, and the shell has to
// come up knowing its own toggle state anyway - so shell.qml restores
// `enabled` from settings.json and applies it unconditionally at startup,
// which also unsticks a tint left behind by a shell that died while on.
//
// Usage from any file: `NightLightService.enabled`.
// Quickshell resolves singletons globally by filename, no import needed.
Singleton {
    id: root

    property bool enabled: false

    readonly property string shaderPath: Quickshell.shellDir + "/assets/shaders/night-light.frag"

    // The per-channel multiply in night-light.frag, duplicated here so the UI
    // can show what the mode actually does. Keep the two in step: a control
    // that previews the wrong warmth is worse than one that previews nothing.
    readonly property real tintRed: 1
    readonly property real tintGreen: 0.82
    readonly property real tintBlue: 0.58

    function tint(base) {
        return Qt.rgba(base.r * tintRed, base.g * tintGreen, base.b * tintBlue, base.a);
    }

    // Set while a toggle arrives during an in-flight hyprctl run. Without it a
    // fast double-toggle would drop the second half and leave the compositor
    // disagreeing with the tile the user is looking at.
    property bool applyPending: false

    function toggle() {
        enabled = !enabled;
    }

    // `hyprctl keyword` does not work against the native Lua config - the
    // whole shell drives compositor options through `hyprctl eval` instead
    // (see the window-border accent in shell.qml for the other caller).
    //
    // `hl.dsp.force_renderer_reload()` in the same expression is not optional.
    // Hyprland only re-renders damaged regions, and setting an option through
    // the Lua API damages nothing - so the new shader lands on whatever the
    // compositor happens to redraw next and the rest of the screen keeps the
    // pixels it already had. That reads as the tint being applied in torn
    // patches until a mouse move damages enough of the output to repair it.
    // The reload forces a full redraw of every monitor; measured at ~5ms with
    // no client teardown, and it is one hyprctl round trip because it rides in
    // the same eval. Every hl.config call in this shell that changes already
    // composited pixels needs it (blur in Settings.qml, the window border in
    // shell.qml); the ones that only change behaviour, like cursor:no_warps,
    // do not.
    function apply() {
        if (applyProcess.running) {
            applyPending = true;
            return ;
        }
        applyPending = false;
        applyProcess.exec(["hyprctl", "eval", "hl.config({ decoration = { screen_shader = \"" + (enabled ? shaderPath : "") + "\" } }) hl.dsp.force_renderer_reload()"]);
    }

    onEnabledChanged: apply()

    Process {
        id: applyProcess

        onExited: {
            if (root.applyPending)
                root.apply();

        }
    }

}
