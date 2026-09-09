pragma Singleton

import QtQuick
import Quickshell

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

    readonly property string shaderDir: Quickshell.shellDir + "/assets/shaders/"
    // Three shaders, not one. The steady state cannot read `time` (a
    // time-varying screen shader freezes wherever damage tracking stops
    // repainting), and the fade cannot be one file because Hyprland gives a
    // screen shader no custom uniforms - there is nothing to tell it which
    // direction to run, so the direction is which file is loaded.
    readonly property string shaderPath: shaderDir + "night-light.frag"
    readonly property string fadeInPath: shaderDir + "night-light-in.frag"
    readonly property string fadeOutPath: shaderDir + "night-light-out.frag"

    // Mirrors FADE_SECONDS in both fade shaders. The transition is driven by
    // the shader's own `time` uniform, so this number only has to say *when the
    // shader is done* - it does not drive the animation itself.
    readonly property int fadeMs: 600
    // Damage tracking has to stay off for the whole fade, plus enough margin to
    // cover the two hyprctl round trips that bracket it.
    readonly property int holdMs: fadeMs + 300

    // Whether a shader of ours is currently loaded, which is not the same as
    // `enabled`: at startup with the toggle off there is nothing to fade *from*
    // and the clear has to be immediate, otherwise every login would flash the
    // tint on for the length of a fade on its way out.
    property bool shaderActive: false

    // The per-channel multiply in night-light.frag, duplicated here so the UI
    // can show what the mode actually does. Keep the two in step: a control
    // that previews the wrong warmth is worse than one that previews nothing.
    readonly property real tintRed: 1
    readonly property real tintGreen: 0.82
    readonly property real tintBlue: 0.58

    function tint(base) {
        return Qt.rgba(base.r * tintRed, base.g * tintGreen, base.b * tintBlue, base.a);
    }

    function toggle() {
        enabled = !enabled;
    }

    function shaderCall(path) {
        return "hl.config({ decoration = { screen_shader = \"" + path + "\" } })";
    }

    // CompositorConfig owns the hyprctl call, the queueing and the damage
    // window - see the long note there for why setting this option is not
    // enough on its own to get it onto the whole screen.
    function apply() {
        settleTimer.stop();
        if (enabled) {
            shaderActive = true;
            CompositorConfig.apply(shaderCall(fadeInPath), holdMs);
            settleTimer.restart();
            return ;
        }
        if (!shaderActive) {
            CompositorConfig.apply(shaderCall(""));
            return ;
        }
        shaderActive = false;
        CompositorConfig.apply(shaderCall(fadeOutPath), holdMs);
        settleTimer.restart();
    }

    onEnabledChanged: apply()

    // Retires the fade shader once it has run out: to the static one if the
    // mode is on, to nothing if it is off. Either way no shader that reads
    // `time` is still loaded when damage tracking comes back. Toggling mid-fade
    // is safe - apply() stops and restarts this with the new direction, and
    // `enabled` is read here at fire time rather than captured.
    Timer {
        id: settleTimer

        interval: root.fadeMs
        onTriggered: CompositorConfig.apply(root.shaderCall(root.enabled ? root.shaderPath : ""))
    }

}
